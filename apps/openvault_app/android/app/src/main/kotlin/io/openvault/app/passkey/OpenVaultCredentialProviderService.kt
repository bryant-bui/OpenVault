package io.openvault.app.passkey

import android.app.Activity
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.os.Build
import android.os.CancellationSignal
import android.os.OutcomeReceiver
import android.util.Log
import androidx.annotation.RequiresApi
import androidx.credentials.exceptions.ClearCredentialException
import androidx.credentials.exceptions.CreateCredentialException
import androidx.credentials.exceptions.GetCredentialException
import androidx.credentials.exceptions.GetCredentialUnknownException
import androidx.credentials.exceptions.NoCredentialException
import androidx.credentials.provider.AuthenticationAction
import androidx.credentials.provider.BeginCreateCredentialRequest
import androidx.credentials.provider.BeginCreateCredentialResponse
import androidx.credentials.provider.BeginCreatePasswordCredentialRequest
import androidx.credentials.provider.BeginCreatePublicKeyCredentialRequest
import androidx.credentials.provider.BeginGetCredentialRequest
import androidx.credentials.provider.BeginGetCredentialResponse
import androidx.credentials.provider.BeginGetPasswordOption
import androidx.credentials.provider.BeginGetPublicKeyCredentialOption
import androidx.credentials.provider.CreateEntry
import androidx.credentials.provider.CredentialProviderService
import androidx.credentials.provider.PasswordCredentialEntry
import androidx.credentials.provider.PendingIntentHandler
import androidx.credentials.provider.ProviderClearCredentialStateRequest
import androidx.credentials.provider.PublicKeyCredentialEntry
import io.openvault.app.ExternalAuthActivity
import io.openvault.app.MainActivity
import io.openvault.app.autofill.AutofillSnapshot
import io.openvault.app.autofill.OpenVaultAutofillService
import org.json.JSONObject
import java.util.concurrent.atomic.AtomicBoolean
import java.util.concurrent.atomic.AtomicInteger

/**
 * Credential Manager provider (Android 14+): passwords and passkeys.
 *
 * Query phase only: entries are built from the in-RAM snapshot
 * Flutter pushes while the vault is unlocked (cleared on lock,
 * never persisted). Entry PendingIntents carry only ids/mode;
 * CredentialResultActivity does confirmation, biometric, FIDO2
 * crypto and Dart-side vault persistence before returning anything.
 *
 * Locked behaviour: get requests get an AuthenticationAction that
 * opens the system-auth gate (Android fingerprint prompt straight
 * away, no intermediate page). That activity must return a fresh
 * BeginGetCredentialResponse (see unlockResultIntent): Credential
 * Manager does not re-query this provider after the action, so a
 * bare RESULT_OK left it showing the locked action again. Create
 * requests still get a
 * CreateEntry (there is no authentication-action concept in the
 * create response) and the activity unlocks first, then continues
 * automatically. Returning an empty create response is what made
 * Chrome claim no password manager was installed on this phone.
 *
 * Native-app passkeys: entries are offered only after Digital
 * Asset Links verification proves the RP authorizes this exact
 * package + signing certificate for the requested rpId (query
 * phase here, re-checked in CredentialResultActivity before any
 * fingerprint or signing). Unverified native callers get no
 * passkey entry and a SecurityError if they reach the activity.
 * Web origins keep the privileged-browser allowlist path.
 */
@RequiresApi(Build.VERSION_CODES.UPSIDE_DOWN_CAKE)
class OpenVaultCredentialProviderService : CredentialProviderService() {

    override fun onBeginGetCredentialRequest(
        request: BeginGetCredentialRequest,
        cancellationSignal: CancellationSignal,
        callback: OutcomeReceiver<BeginGetCredentialResponse, GetCredentialException>,
    ) {
        fun deliver(response: BeginGetCredentialResponse?) {
            runCatching {
                if (response == null) {
                    // Empty get: say so, so Credential Manager can
                    // fall through to other providers instead of
                    // showing an empty OpenVault sheet.
                    callback.onError(
                        NoCredentialException(
                            "No matching credential in OpenVault",
                        ),
                    )
                } else {
                    callback.onResult(response)
                }
            }
        }
        if (!OpenVaultAutofillService.ramVaultUnlocked) {
            // Warm the Digital Asset Links cache while the user
            // unlocks, so the response built right after the
            // fingerprint can already include native passkeys
            // (one fingerprint total, no retry). The unlock action
            // itself is offered immediately, exactly as before.
            runCatching {
                nativePasskeyRequests(request, requireMatchingEntry = false)
                    .forEach { (rpId, caller) ->
                        DigitalAssetLinksVerifier.prefetch(
                            rpId, caller.packageName, caller.fingerprints,
                        )
                    }
            }
            deliver(
                runCatching { buildGetResponse(request) }
                    .onFailure { Log.w(TAG, "beginGet failed", it) }
                    .getOrNull(),
            )
            return
        }
        val nativeRequests = runCatching {
            nativePasskeyRequests(request, requireMatchingEntry = true)
        }.getOrDefault(emptyList())
        if (nativeRequests.isEmpty()) {
            deliver(
                runCatching { buildGetResponse(request) }
                    .onFailure { Log.w(TAG, "beginGet failed", it) }
                    .getOrNull(),
            )
            return
        }
        // Native caller with a matching passkey: verify the RP
        // association before offering the entry, so an unverified
        // app never even sees an OpenVault passkey in the selector.
        val cancelled = AtomicBoolean(false)
        cancellationSignal.setOnCancelListener { cancelled.set(true) }
        val verifiedRpIds = mutableSetOf<String>()
        val remaining = AtomicInteger(nativeRequests.size)
        for ((rpId, caller) in nativeRequests) {
            DigitalAssetLinksVerifier.verifyAsync(
                rpId, caller.packageName, caller.fingerprints,
            ) { result ->
                if (result is DigitalAssetLinksVerifier.Result.Verified) {
                    synchronized(verifiedRpIds) { verifiedRpIds.add(rpId) }
                } else {
                    Log.w(TAG, "beginGet native DAL rejected rpId=$rpId")
                }
                if (remaining.decrementAndGet() == 0 &&
                    !cancelled.get()
                ) {
                    deliver(
                        runCatching {
                            buildUnlockedGetResponse(
                                this, request,
                                verifiedNativeRpIds =
                                    synchronized(verifiedRpIds) {
                                        verifiedRpIds.toSet()
                                    },
                            )
                        }.onFailure {
                            Log.w(TAG, "beginGet failed", it)
                        }.getOrNull(),
                    )
                }
            }
        }
    }

    /** Native (non-browser) passkey options in this request with a
     *  syntactically valid rpId and a resolvable caller identity.
     *  With [requireMatchingEntry], only rpIds that actually have a
     *  stored passkey (respecting allowCredentials) are returned,
     *  so no network fetch happens for requests we cannot serve. */
    private fun nativePasskeyRequests(
        request: BeginGetCredentialRequest,
        requireMatchingEntry: Boolean,
    ): List<Pair<String, PasskeyOriginResolver.NativeCaller>> {
        val callingApp = request.callingAppInfo ?: return emptyList()
        if (PasskeyOriginResolver.resolveWebOrigin(this, callingApp) !=
            null
        ) {
            return emptyList() // privileged browser: web path
        }
        val caller = PasskeyOriginResolver
            .resolveNativeCaller(callingApp) ?: return emptyList()
        val entries = if (requireMatchingEntry) {
            AutofillSnapshot.parse(
                OpenVaultAutofillService.ramAutofillSnapshotJson,
            )
        } else {
            emptyList()
        }
        val result = mutableListOf<
            Pair<String, PasskeyOriginResolver.NativeCaller>>()
        for (option in request.beginGetCredentialOptions) {
            if (option !is BeginGetPublicKeyCredentialOption) continue
            val options = runCatching { JSONObject(option.requestJson) }
                .getOrNull() ?: continue
            val rpId = options.optString("rpId").lowercase()
            if (!DigitalAssetLinksVerifier.isValidRpId(rpId)) continue
            if (result.any { it.first == rpId }) continue
            if (requireMatchingEntry) {
                val allowIds = allowCredentialIds(options)
                val hasMatch = entries.any { entry ->
                    entry.passkeys.any { passkey ->
                        AutofillSnapshot.rpIdsEqual(passkey.rpId, rpId) &&
                            (allowIds.isEmpty() ||
                                PasskeyCrypto.normalizeCredentialId(
                                    passkey.credentialId,
                                ) in allowIds)
                    }
                }
                if (!hasMatch) continue
            }
            result.add(rpId to caller)
        }
        return result
    }

    /** Null = unlocked but nothing matches (NoCredentialException). */
    private fun buildGetResponse(
        request: BeginGetCredentialRequest,
    ): BeginGetCredentialResponse? {
        val builder = BeginGetCredentialResponse.Builder()
        if (!OpenVaultAutofillService.ramVaultUnlocked) {
            Log.i(TAG, "beginGet locked, offering unlock")
            // Locked / process restarted: offer unlock instead of
            // silently returning nothing (also for passkey-only
            // requests, which previously got an empty response).
            builder.addAuthenticationAction(
                AuthenticationAction.Builder(
                    "Unlock OpenVault",
                    unlockPendingIntent(),
                ).build(),
            )
            return builder.build()
        }

        return buildUnlockedGetResponse(this, request)
    }

    override fun onBeginCreateCredentialRequest(
        request: BeginCreateCredentialRequest,
        cancellationSignal: CancellationSignal,
        callback: OutcomeReceiver<BeginCreateCredentialResponse, CreateCredentialException>,
    ) {
        fun deliver(response: BeginCreateCredentialResponse) {
            runCatching { callback.onResult(response) }
        }
        // Native-app passkey creation: only offer OpenVault after
        // Digital Asset Links proves the RP authorizes this exact
        // package + signing certificate. Web/password creation
        // keeps the synchronous path below.
        val nativeCreate = runCatching {
            if (request !is BeginCreatePublicKeyCredentialRequest) {
                null
            } else {
                val callingApp = request.callingAppInfo
                val rpId = JSONObject(request.requestJson)
                    .optJSONObject("rp")?.optString("id")
                    ?.lowercase().orEmpty()
                if (callingApp == null ||
                    PasskeyOriginResolver.resolveWebOrigin(
                        this, callingApp,
                    ) != null ||
                    !DigitalAssetLinksVerifier.isValidRpId(rpId)
                ) {
                    null
                } else {
                    PasskeyOriginResolver.resolveNativeCaller(callingApp)
                        ?.let { rpId to it }
                }
            }
        }.getOrNull()
        val isNativePasskeyCreate =
            request is BeginCreatePublicKeyCredentialRequest &&
                runCatching {
                    val callingApp = request.callingAppInfo
                    callingApp != null &&
                        PasskeyOriginResolver.resolveWebOrigin(
                            this, callingApp,
                        ) == null
                }.getOrDefault(false)
        if (isNativePasskeyCreate && nativeCreate == null) {
            // Native caller we cannot identify/validate: offer
            // nothing instead of an entry that would fail later.
            Log.w(TAG, "beginCreate native caller not identifiable")
            deliver(BeginCreateCredentialResponse.Builder().build())
            return
        }
        if (nativeCreate != null) {
            val cancelled = AtomicBoolean(false)
            cancellationSignal.setOnCancelListener {
                cancelled.set(true)
            }
            val (rpId, caller) = nativeCreate
            DigitalAssetLinksVerifier.verifyAsync(
                rpId, caller.packageName, caller.fingerprints,
            ) { result ->
                if (cancelled.get()) return@verifyAsync
                if (result is
                    DigitalAssetLinksVerifier.Result.Verified
                ) {
                    deliver(
                        runCatching { buildCreateResponse(request) }
                            .onFailure {
                                Log.w(TAG, "beginCreate failed", it)
                            }
                            .getOrElse {
                                BeginCreateCredentialResponse
                                    .Builder().build()
                            },
                    )
                } else {
                    Log.w(
                        TAG,
                        "beginCreate native DAL rejected rpId=$rpId",
                    )
                    deliver(
                        BeginCreateCredentialResponse.Builder().build(),
                    )
                }
            }
            return
        }
        val response = runCatching { buildCreateResponse(request) }
            .onFailure { Log.w(TAG, "beginCreate failed", it) }
            .getOrElse { BeginCreateCredentialResponse.Builder().build() }
        deliver(response)
    }

    private fun buildCreateResponse(
        request: BeginCreateCredentialRequest,
    ): BeginCreateCredentialResponse {
        val builder = BeginCreateCredentialResponse.Builder()
        when (request) {
            is BeginCreatePublicKeyCredentialRequest -> {
                val options = runCatching {
                    JSONObject(request.requestJson)
                }.getOrNull()
                val rp = options?.optJSONObject("rp")
                val rpId = rp?.optString("id")?.lowercase().orEmpty()
                val user = options?.optJSONObject("user")
                val accountName = user?.optString("name")
                    ?.takeIf { it.isNotEmpty() }
                    ?: rp?.optString("name")?.takeIf { it.isNotEmpty() }
                    ?: rpId.ifEmpty { "OpenVault" }
                // Offered even while locked: the activity unlocks
                // first, then persists via Dart before responding.
                builder.addCreateEntry(
                    CreateEntry.Builder(
                        accountName,
                        entryPendingIntent(
                            this,
                            CredentialResultActivity.MODE_PASSKEY_CREATE,
                            rpId.ifEmpty { "passkey" },
                        ),
                    ).setDescription(
                        if (rpId.isNotEmpty()) {
                            "Save passkey in OpenVault for $rpId"
                        } else {
                            "Save passkey in OpenVault"
                        },
                    ).build(),
                )
                Log.i(TAG, "beginCreate passkey rpId=$rpId")
            }
            is BeginCreatePasswordCredentialRequest -> {
                builder.addCreateEntry(
                    CreateEntry.Builder(
                        "OpenVault",
                        entryPendingIntent(
                            this,
                            CredentialResultActivity.MODE_PASSWORD_CREATE,
                            "password",
                        ),
                    ).setDescription("Save password in OpenVault").build(),
                )
                Log.i(TAG, "beginCreate password")
            }
            else -> Log.i(TAG, "beginCreate unsupported ${request.type}")
        }
        return builder.build()
    }

    override fun onClearCredentialStateRequest(
        request: ProviderClearCredentialStateRequest,
        cancellationSignal: CancellationSignal,
        callback: OutcomeReceiver<Void?, ClearCredentialException>,
    ) {
        runCatching { callback.onResult(null) }
    }


    private fun unlockPendingIntent(): PendingIntent {
        val intent = Intent(this, ExternalAuthActivity::class.java).apply {
            action = "io.openvault.app.action.CREDENTIAL_UNLOCK.v2"
            putExtra(
                MainActivity.EXTRA_OV_ROUTE,
                "/autofill/auth?origin=credential&external=1",
            )
            // Deliberately NO FLAG_ACTIVITY_NEW_TASK: Credential
            // Manager starts this PendingIntent for a result in the
            // calling task. A new task breaks that result chain, so
            // the BeginGet response built after fingerprint unlock
            // never reached the selector and it offered unlock again.
            // The v2 action + new request code
            // below are load-bearing: PendingIntent identity ignores
            // extras and FLAG_UPDATE_CURRENT only replaces extras, so
            // reusing the pre-fix identity kept the old intent's
            // FLAG_ACTIVITY_NEW_TASK alive in the system even after
            // the flag was removed here (logcat 2026-12-20: flg=
            // 0x10000000, 'launching as a new task, so cancelling
            // activity result', entries=1 built but never delivered).
            // If these flags ever change again, bump the action/
            // request code again instead of reusing this identity.
        }
        return PendingIntent.getActivity(
            this,
            2003,
            intent,
            PendingIntent.FLAG_MUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
        )
    }

    companion object {
        private const val TAG = "OpenVaultCredProvider"
        private const val MAX_ENTRIES = 20

        // Legacy Kotlin provider gave every entry PendingIntent a
        // fresh request code. Reusing one deterministic identity
        // (mode+credential hash) across Credential Manager sessions
        // left the selector sending a stale PendingIntent whose
        // fill-in ProviderGetCredentialRequest never arrived, so
        // CredentialResultActivity cancelled instantly and the
        // selector looped back on every "Đăng nhập" tap
        // (device log 2026-12-20 19:56: selection started, no
        // assertion, no error). Unique identity per entry build
        // forces Android to deliver this session's request.
        private val entryRequestCode = AtomicInteger(4000)

        /**
         * Entries for an unlocked vault. Shared by the query phase
         * and by the AuthenticationAction result: after fingerprint
         * unlock the activity rebuilds the response from the
         * original BeginGet request instead of expecting Credential
         * Manager to ask again. Null = nothing matches.
         */
        fun buildUnlockedGetResponse(
            context: Context,
            request: BeginGetCredentialRequest,
            justUnlocked: Boolean = false,
            verifiedNativeRpIds: Set<String> = emptySet(),
        ): BeginGetCredentialResponse? {
            val builder = BeginGetCredentialResponse.Builder()
            val entries = AutofillSnapshot.parse(
                OpenVaultAutofillService.ramAutofillSnapshotJson,
            )
            val callingApp = request.callingAppInfo
            val webOrigin = callingApp?.let {
                PasskeyOriginResolver.resolveWebOrigin(context, it)
            }
            val host = webOrigin?.let { AutofillSnapshot.normalizeHost(it) } ?: ""
            var added = 0

            for (option in request.beginGetCredentialOptions) {
                when (option) {
                    is BeginGetPasswordOption -> {
                        for (entry in entries) {
                            if (added >= MAX_ENTRIES) break
                            if (entry.password.isEmpty()) continue
                            if (option.allowedUserIds.isNotEmpty() &&
                                entry.username !in option.allowedUserIds
                            ) continue
                            val matches = if (host.isNotEmpty()) {
                                AutofillSnapshot.hostMatches(entry, host)
                            } else {
                                AutofillSnapshot.packageMatches(
                                    entry, callingApp?.packageName,
                                )
                            }
                            if (!matches) continue
                            builder.addCredentialEntry(
                                PasswordCredentialEntry.Builder(
                                    context,
                                    entry.username.ifEmpty {
                                        entry.title.ifEmpty { "OpenVault Login" }
                                    },
                                    entryPendingIntent(
                                        context,
                                        CredentialResultActivity.MODE_PASSWORD_GET,
                                        entry.id,
                                    ),
                                    option,
                                ).setDisplayName(
                                    entry.title.ifEmpty {
                                        entry.domains.firstOrNull() ?: "OpenVault Login"
                                    },
                                ).build(),
                            )
                            added++
                        }
                    }
                    is BeginGetPublicKeyCredentialOption -> {
                        val options = runCatching {
                            JSONObject(option.requestJson)
                        }.getOrNull() ?: continue
                        val rpId = options.optString("rpId").lowercase()
                        if (webOrigin != null) {
                            // Privileged browser: origin host must
                            // be the rpId or a subdomain of it.
                            if (rpId.isEmpty() ||
                                !hostMatchesRpId(host, rpId)
                            ) continue
                        } else if (rpId !in verifiedNativeRpIds) {
                            // Native app without a verified Digital
                            // Asset Links association for this rpId:
                            // never offer the passkey.
                            continue
                        }
                        val allowIds = allowCredentialIds(options)
                        for (entry in entries) {
                            for (passkey in entry.passkeys) {
                                if (added >= MAX_ENTRIES) break
                                if (!AutofillSnapshot.rpIdsEqual(passkey.rpId, rpId)) {
                                    continue
                                }
                                if (allowIds.isNotEmpty() &&
                                    PasskeyCrypto.normalizeCredentialId(
                                        passkey.credentialId,
                                    ) !in allowIds
                                ) continue
                                builder.addCredentialEntry(
                                    PublicKeyCredentialEntry.Builder(
                                        context,
                                        passkey.userName.ifEmpty {
                                            entry.username.ifEmpty { rpId }
                                        },
                                        entryPendingIntent(
                                            context,
                                            CredentialResultActivity.MODE_PASSKEY_GET,
                                            PasskeyCrypto.normalizeCredentialId(
                                                passkey.credentialId,
                                            ),
                                            // Unlock happened inside
                                            // this same flow moments
                                            // ago: carry a one-time
                                            // RAM grant so tapping
                                            // the entry signs without
                                            // a second fingerprint.
                                            reuseToken = if (justUnlocked) {
                                                CredentialUnlockReuse.issue(
                                                    passkey.credentialId,
                                                )
                                            } else {
                                                null
                                            },
                                        ),
                                        option,
                                    ).setDisplayName(
                                        passkey.userDisplayName.ifEmpty {
                                            entry.title.ifEmpty { rpId }
                                        },
                                    ).build(),
                                )
                                added++
                            }
                        }
                    }
                    else -> Unit
                }
            }
            Log.i(
                TAG,
                "beginGet entries=$added host=$host justUnlocked=$justUnlocked",
            )
            return if (added == 0) null else builder.build()
        }

        /** Normalized allowCredentials ids from get options. */
        fun allowCredentialIds(options: JSONObject): Set<String> {
            val allowIds = mutableSetOf<String>()
            options.optJSONArray("allowCredentials")?.let { arr ->
                for (i in 0 until arr.length()) {
                    arr.optJSONObject(i)?.optString("id")
                        ?.takeIf { it.isNotEmpty() }
                        ?.let {
                            allowIds.add(
                                PasskeyCrypto.normalizeCredentialId(it),
                            )
                        }
                }
            }
            return allowIds
        }

        /** rpIds in this request whose native association is
         *  already verified in the RAM cache (prefetched during
         *  the locked query phase). Synchronous, no network: the
         *  unlock result must be built immediately after the
         *  fingerprint. A cache miss simply offers no native
         *  entry this time; retrying re-verifies in the query
         *  phase. Fail closed either way. */
        fun cachedVerifiedNativeRpIds(
            context: Context,
            request: BeginGetCredentialRequest,
        ): Set<String> {
            val callingApp = request.callingAppInfo ?: return emptySet()
            if (PasskeyOriginResolver.resolveWebOrigin(
                    context, callingApp,
                ) != null
            ) {
                return emptySet()
            }
            val caller = PasskeyOriginResolver
                .resolveNativeCaller(callingApp) ?: return emptySet()
            val normalized = caller.fingerprints
                .mapNotNull {
                    DigitalAssetLinksVerifier.normalizeFingerprint(it)
                }.toSet()
            val result = mutableSetOf<String>()
            for (option in request.beginGetCredentialOptions) {
                if (option !is BeginGetPublicKeyCredentialOption) {
                    continue
                }
                val rpId = runCatching {
                    JSONObject(option.requestJson)
                        .optString("rpId").lowercase()
                }.getOrDefault("")
                if (DigitalAssetLinksVerifier.isValidRpId(rpId) &&
                    DigitalAssetLinksVerifier.isCachedVerified(
                        rpId, caller.packageName, normalized,
                    )
                ) {
                    result.add(rpId)
                }
            }
            return result
        }

        /**
         * Result intent for the locked AuthenticationAction, or null
         * when this activity was not launched by Credential Manager
         * with a BeginGet request (e.g. CredentialResultActivity
         * launched the unlock gate itself and continues on resume).
         * Returning only RESULT_OK here was the fingerprint loop:
         * the selector kept the locked response and offered unlock
         * again even though the vault had just unlocked.
         */
        fun unlockResultIntent(activity: Activity): Intent? {
            val request = runCatching {
                PendingIntentHandler.retrieveBeginGetCredentialRequest(
                    activity.intent,
                )
            }.getOrNull() ?: return null
            val result = Intent()
            if (!OpenVaultAutofillService.ramVaultUnlocked) {
                PendingIntentHandler.setGetCredentialException(
                    result,
                    GetCredentialUnknownException(
                        "OpenVault is still locked",
                    ),
                )
                return result
            }
            val response = runCatching {
                buildUnlockedGetResponse(
                    activity,
                    request,
                    justUnlocked = true,
                    verifiedNativeRpIds =
                        cachedVerifiedNativeRpIds(activity, request),
                )
            }.onFailure { Log.w(TAG, "unlock result failed", it) }
                .getOrNull()
            if (response == null) {
                PendingIntentHandler.setGetCredentialException(
                    result,
                    NoCredentialException(
                        "No matching credential in OpenVault",
                    ),
                )
            } else {
                PendingIntentHandler.setBeginGetCredentialResponse(
                    result,
                    response,
                )
            }
            return result
        }

        private fun entryPendingIntent(
            context: Context,
            mode: String,
            key: String,
            reuseToken: String? = null,
        ): PendingIntent {
            val intent = Intent(
                context,
                CredentialResultActivity::class.java,
            ).apply {
                // Unique action + request code per build (see
                // entryRequestCode): PendingIntent identity ignores
                // extras, so a reused identity can carry a previous
                // session's fill-in request. No data URI (nothing
                // here is a Flutter deep link).
                action = "io.openvault.app.action.CREDENTIAL.$mode." +
                    key.hashCode().toString(16) + "." +
                    entryRequestCode.incrementAndGet()
                putExtra(CredentialResultActivity.EXTRA_MODE, mode)
                putExtra(CredentialResultActivity.EXTRA_ENTRY_ID, key)
                if (reuseToken != null) {
                    putExtra(
                        CredentialResultActivity.EXTRA_REUSE_TOKEN,
                        reuseToken,
                    )
                }
            }
            return PendingIntent.getActivity(
                context,
                entryRequestCode.get(),
                intent,
                PendingIntent.FLAG_MUTABLE or
                    PendingIntent.FLAG_UPDATE_CURRENT,
            )
        }

        /** Origin host must be the rpId or a subdomain of it
         * (www-insensitive, see AutofillSnapshot.hostMatchesRpId). */
        fun hostMatchesRpId(host: String, rpId: String): Boolean =
            AutofillSnapshot.hostMatchesRpId(host, rpId)
    }
}
