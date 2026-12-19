package io.openvault.app.passkey

import android.app.PendingIntent
import android.content.Intent
import android.os.Build
import android.os.CancellationSignal
import android.os.OutcomeReceiver
import android.util.Log
import androidx.annotation.RequiresApi
import androidx.credentials.exceptions.ClearCredentialException
import androidx.credentials.exceptions.CreateCredentialException
import androidx.credentials.exceptions.GetCredentialException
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
import androidx.credentials.provider.ProviderClearCredentialStateRequest
import androidx.credentials.provider.PublicKeyCredentialEntry
import io.openvault.app.ExternalAuthActivity
import io.openvault.app.MainActivity
import io.openvault.app.autofill.AutofillSnapshot
import io.openvault.app.autofill.OpenVaultAutofillService
import org.json.JSONObject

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
 * away, no intermediate page); create requests still get a
 * CreateEntry (there is no authentication-action concept in the
 * create response) and the activity unlocks first, then continues
 * automatically. Returning an empty create response is what made
 * Chrome claim no password manager was installed on this phone.
 *
 * Passkeys are web-origin only for now: native-app rpId use needs
 * Digital Asset Links verification (not implemented), so those
 * entries are not offered / are rejected in the activity.
 */
@RequiresApi(Build.VERSION_CODES.UPSIDE_DOWN_CAKE)
class OpenVaultCredentialProviderService : CredentialProviderService() {

    override fun onBeginGetCredentialRequest(
        request: BeginGetCredentialRequest,
        cancellationSignal: CancellationSignal,
        callback: OutcomeReceiver<BeginGetCredentialResponse, GetCredentialException>,
    ) {
        val response = runCatching { buildGetResponse(request) }
            .onFailure { Log.w(TAG, "beginGet failed", it) }
            .getOrNull()
        runCatching {
            if (response == null) {
                // Empty get: say so, so Credential Manager can fall
                // through to other providers instead of showing an
                // empty OpenVault sheet.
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

    /** Null = unlocked but nothing matches (NoCredentialException). */
    private fun buildGetResponse(
        request: BeginGetCredentialRequest,
    ): BeginGetCredentialResponse? {
        val builder = BeginGetCredentialResponse.Builder()
        val entries = AutofillSnapshot.parse(
            OpenVaultAutofillService.ramAutofillSnapshotJson,
        )
        if (!OpenVaultAutofillService.ramVaultUnlocked) {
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

        val callingApp = request.callingAppInfo
        val webOrigin = callingApp?.let {
            PasskeyOriginResolver.resolveWebOrigin(this, it)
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
                                this,
                                entry.username.ifEmpty {
                                    entry.title.ifEmpty { "OpenVault Login" }
                                },
                                entryPendingIntent(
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
                    if (webOrigin == null) continue // native app: no DAL yet
                    val options = runCatching {
                        JSONObject(option.requestJson)
                    }.getOrNull() ?: continue
                    val rpId = options.optString("rpId").lowercase()
                    if (rpId.isEmpty() || !hostMatchesRpId(host, rpId)) continue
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
                                    this,
                                    passkey.userName.ifEmpty {
                                        entry.username.ifEmpty { rpId }
                                    },
                                    entryPendingIntent(
                                        CredentialResultActivity.MODE_PASSKEY_GET,
                                        PasskeyCrypto.normalizeCredentialId(
                                            passkey.credentialId,
                                        ),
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
        Log.i(TAG, "beginGet entries=$added host=$host")
        return if (added == 0) null else builder.build()
    }

    override fun onBeginCreateCredentialRequest(
        request: BeginCreateCredentialRequest,
        cancellationSignal: CancellationSignal,
        callback: OutcomeReceiver<BeginCreateCredentialResponse, CreateCredentialException>,
    ) {
        val response = runCatching { buildCreateResponse(request) }
            .onFailure { Log.w(TAG, "beginCreate failed", it) }
            .getOrElse { BeginCreateCredentialResponse.Builder().build() }
        runCatching { callback.onResult(response) }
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

    private fun entryPendingIntent(mode: String, key: String): PendingIntent {
        val intent = Intent(this, CredentialResultActivity::class.java).apply {
            // Unique action: PendingIntent identity ignores extras.
            // No data URI (nothing here is a Flutter deep link).
            action = "io.openvault.app.action.CREDENTIAL.$mode." +
                key.hashCode().toString(16)
            putExtra(CredentialResultActivity.EXTRA_MODE, mode)
            putExtra(CredentialResultActivity.EXTRA_ENTRY_ID, key)
        }
        return PendingIntent.getActivity(
            this,
            (mode + key).hashCode(),
            intent,
            PendingIntent.FLAG_MUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
        )
    }

    private fun unlockPendingIntent(): PendingIntent {
        val intent = Intent(this, ExternalAuthActivity::class.java).apply {
            action = "io.openvault.app.action.CREDENTIAL_UNLOCK"
            putExtra(
                MainActivity.EXTRA_OV_ROUTE,
                "/autofill/auth?origin=credential&external=1",
            )
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        }
        return PendingIntent.getActivity(
            this,
            2002,
            intent,
            PendingIntent.FLAG_MUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
        )
    }

    companion object {
        private const val TAG = "OpenVaultCredProvider"
        private const val MAX_ENTRIES = 20

        /** Origin host must be the rpId or a subdomain of it
         * (www-insensitive, see AutofillSnapshot.hostMatchesRpId). */
        fun hostMatchesRpId(host: String, rpId: String): Boolean =
            AutofillSnapshot.hostMatchesRpId(host, rpId)
    }
}
