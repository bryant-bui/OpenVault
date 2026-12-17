package io.openvault.app.autofill

import android.app.PendingIntent
import android.app.assist.AssistStructure
import android.content.Context
import android.content.Intent
import android.os.Build
import android.os.CancellationSignal
import android.service.autofill.AutofillService
import android.service.autofill.Dataset
import android.service.autofill.FillCallback
import android.service.autofill.FillRequest
import android.service.autofill.FillResponse
import android.service.autofill.Presentations
import android.service.autofill.SaveCallback
import android.service.autofill.SaveInfo
import android.service.autofill.SaveRequest
import android.view.autofill.AutofillId
import android.view.autofill.AutofillValue
import android.widget.RemoteViews
import androidx.annotation.RequiresApi
import io.openvault.app.MainActivity
import org.json.JSONArray
import org.json.JSONObject

class OpenVaultAutofillService : AutofillService() {

    private data class MatchedNode(
        val id: AutofillId,
        val kind: AutofillFieldKind,
        val currentValue: String?,
    )

    override fun onFillRequest(
        request: FillRequest,
        cancellationSignal: CancellationSignal,
        callback: FillCallback,
    ) {
        // Autofill must never crash the host app: any failure -> no fill.
        runCatching { handleFillRequest(request, callback) }
            .onFailure { runCatching { callback.onSuccess(null) } }
    }

    private fun handleFillRequest(request: FillRequest, callback: FillCallback) {
        val latest = request.fillContexts.lastOrNull() ?: run {
            callback.onSuccess(null)
            return
        }
        val structure = latest.structure
        // Never serve our own app (defense in depth with MainActivity).
        if (structure.activityComponent?.packageName == packageName) {
            callback.onSuccess(null)
            return
        }
        val nodes = mutableListOf<MatchedNode>()
        var webDomain: String? = null

        for (i in 0 until structure.windowNodeCount) {
            val win = structure.getWindowNodeAt(i)
            traverse(win.rootViewNode, nodes) { domain ->
                if (webDomain.isNullOrEmpty() && !domain.isNullOrBlank()) {
                    webDomain = domain
                }
            }
        }

        val targetPackage = structure.activityComponent?.packageName.orEmpty()
        val usernameNode = nodes.firstOrNull {
            it.kind == AutofillFieldKind.EMAIL || it.kind == AutofillFieldKind.USERNAME
        }
        val passwordNode = nodes.firstOrNull {
            it.kind == AutofillFieldKind.PASSWORD || it.kind == AutofillFieldKind.NEW_PASSWORD
        }
        val otpNode = nodes.firstOrNull { it.kind == AutofillFieldKind.OTP }

        if (usernameNode == null && passwordNode == null && otpNode == null) {
            callback.onSuccess(null)
            return
        }

        val prefs = getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        val antiPhishing = prefs.getBoolean("anti_phishing_enabled", true)
        val snapshotJson = ramAutofillSnapshotJson
        val entries = runCatching { JSONArray(snapshotJson) }.getOrElse { JSONArray() }
        val savedDomains = mutableListOf<String>()
        for (idx in 0 until entries.length()) {
            val obj = entries.optJSONObject(idx) ?: continue
            val d = obj.optString("domain")
            if (d.isNotEmpty()) savedDomains.add(d)
        }

        val currentHost = webDomain ?: ""
        val spoofedFrom = if (antiPhishing && currentHost.isNotEmpty()) {
            SmartAutofillClassifier.detectLookalikeDomain(currentHost, savedDomains)
        } else {
            null
        }

        val responseBuilder = FillResponse.Builder()

        if (spoofedFrom != null) {
            val warningTitle = "Warning: Lookalike of $spoofedFrom"
            val warningId = usernameNode?.id ?: passwordNode?.id ?: otpNode?.id
            if (warningId == null) {
                // Never build an empty FillResponse: it throws and can
                // crash the host app. No fill is always callback(null).
                callback.onSuccess(null)
                return
            }
            run {
                val warnDataset = buildDataset(
                    fieldValues = listOf(warningId to null),
                    title = warningTitle,
                    subtitle = currentHost,
                )
                responseBuilder.addDataset(warnDataset)
            }
            callback.onSuccess(responseBuilder.build())
            return
        }

        var matchedDatasets = 0
        for (idx in 0 until entries.length()) {
            val obj = entries.optJSONObject(idx) ?: continue
            val domain = obj.optString("domain")
            // Optional snapshot fields (Flutter may send them; absent =
            // legacy behaviour): "domains" = every URI host of the item,
            // "packageName" = androidapp:// package, "allowSubdomain".
            // Empty strings must never match: an entry without a package
            // previously equalled an empty target package and could fill
            // into an unidentified app.
            val entryPackage = obj.optString("packageName")
            val allowSubdomain = obj.optBoolean("allowSubdomain", true)
            val hosts = mutableListOf(domain)
            obj.optJSONArray("domains")?.let { arr ->
                for (j in 0 until arr.length()) hosts.add(arr.optString(j))
            }
            val hostMatches = currentHost.isNotEmpty() && hosts.any { host ->
                host.isNotEmpty() &&
                    (currentHost.equals(host, ignoreCase = true) ||
                        (allowSubdomain &&
                            currentHost.endsWith(".$host", ignoreCase = true)))
            }
            val packageMatches = entryPackage.isNotEmpty() &&
                targetPackage.isNotEmpty() &&
                entryPackage.equals(targetPackage, ignoreCase = true)
            if (!hostMatches && !packageMatches) continue

            val fields = mutableListOf<Pair<AutofillId, AutofillValue?>>()
            val user = obj.optString("username")
            val pw = obj.optString("password")
            if (usernameNode != null && user.isNotEmpty()) {
                fields.add(usernameNode.id to AutofillValue.forText(user))
            }
            if (passwordNode != null && pw.isNotEmpty()) {
                fields.add(passwordNode.id to AutofillValue.forText(pw))
            }
            if (fields.isEmpty()) continue

            responseBuilder.addDataset(
                buildDataset(
                    fieldValues = fields,
                    title = obj.optString("title", domain.ifEmpty { "OpenVault Login" }),
                    subtitle = user,
                ),
            )
            matchedDatasets++
        }

        // Locked / never-synced vault: the RAM snapshot is empty, so a
        // SaveInfo-only response makes OpenVault invisible in the fill
        // UI. Offer an honest "unlock" dataset instead: tapping it opens
        // the app; after unlocking (which must re-sync the snapshot) the
        // user taps the field again. No credential values are attached.
        // When the snapshot is non-empty but nothing matches this site,
        // stay silent rather than advertising the vault everywhere.
        if (matchedDatasets == 0 && entries.length() == 0) {
            val authIds = listOfNotNull(usernameNode?.id, passwordNode?.id)
            if (authIds.isNotEmpty()) {
                responseBuilder.addDataset(buildUnlockDataset(authIds))
                matchedDatasets++
            }
        }

        val neverSaveSet = prefs.getStringSet("never_save_domains", emptySet()).orEmpty()
        val isNeverSave = currentHost.isNotEmpty() &&
            neverSaveSet.any { d ->
                currentHost.equals(d, ignoreCase = true) ||
                    currentHost.endsWith(".$d", ignoreCase = true)
            }

        if (!isNeverSave && (usernameNode != null || passwordNode != null)) {
            val saveIds = listOfNotNull(usernameNode?.id, passwordNode?.id).toTypedArray()
            val saveType = SaveInfo.SAVE_DATA_TYPE_USERNAME or SaveInfo.SAVE_DATA_TYPE_PASSWORD
            responseBuilder.setSaveInfo(SaveInfo.Builder(saveType, saveIds).build())
        }

        callback.onSuccess(if (matchedDatasets > 0 || (!isNeverSave && (usernameNode != null || passwordNode != null))) responseBuilder.build() else null)
    }

    override fun onSaveRequest(request: SaveRequest, callback: SaveCallback) {
        runCatching { handleSaveRequest(request, callback) }
            .onFailure { runCatching { callback.onSuccess() } }
    }

    private fun handleSaveRequest(request: SaveRequest, callback: SaveCallback) {
        val latest = request.fillContexts.lastOrNull() ?: run {
            callback.onSuccess()
            return
        }
        val structure = latest.structure
        // Never capture credentials typed into OpenVault itself.
        if (structure.activityComponent?.packageName == packageName) {
            callback.onSuccess()
            return
        }
        val nodes = mutableListOf<MatchedNode>()
        var webDomain: String? = null
        for (i in 0 until structure.windowNodeCount) {
            traverse(structure.getWindowNodeAt(i).rootViewNode, nodes) { domain ->
                if (webDomain.isNullOrEmpty() && !domain.isNullOrBlank()) {
                    webDomain = domain
                }
            }
        }
        val usernameVal = nodes.firstOrNull {
            it.kind == AutofillFieldKind.EMAIL || it.kind == AutofillFieldKind.USERNAME
        }?.currentValue
        val passwordVal = nodes.firstOrNull {
            it.kind == AutofillFieldKind.PASSWORD || it.kind == AutofillFieldKind.NEW_PASSWORD
        }?.currentValue

        if (!passwordVal.isNullOrEmpty()) {
            val pending = JSONObject()
                .put("domain", webDomain ?: structure.activityComponent?.packageName.orEmpty())
                .put("username", usernameVal ?: "")
                .put("password", passwordVal)
            ramPendingAutofillSaveJson = pending.toString()
        }
        callback.onSuccess()
    }

    @Suppress("DEPRECATION")
    private fun buildUnlockDataset(ids: List<AutofillId>): Dataset {
        val remoteView = RemoteViews(packageName, android.R.layout.simple_list_item_2).apply {
            setTextViewText(android.R.id.text1, "OpenVault")
            setTextViewText(android.R.id.text2, "Unlock OpenVault to autofill")
        }
        val intent = Intent(this, MainActivity::class.java).apply {
            putExtra("autofill_unlock_request", true)
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
        }
        val pendingIntent = PendingIntent.getActivity(
            this,
            2001,
            intent,
            PendingIntent.FLAG_MUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
        )
        val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            Dataset.Builder(
                Presentations.Builder().setMenuPresentation(remoteView).build(),
            )
        } else {
            Dataset.Builder(remoteView)
        }
        for (id in ids) builder.setValue(id, null)
        builder.setAuthentication(pendingIntent.intentSender)
        return builder.build()
    }

    @Suppress("DEPRECATION")
    private fun buildDataset(
        fieldValues: List<Pair<AutofillId, AutofillValue?>>,
        title: String,
        subtitle: String,
    ): Dataset {
        val remoteView = RemoteViews(packageName, android.R.layout.simple_list_item_2).apply {
            setTextViewText(android.R.id.text1, title)
            setTextViewText(android.R.id.text2, subtitle)
        }

        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            buildDatasetTiramisu(fieldValues, remoteView)
        } else {
            val builder = Dataset.Builder(remoteView)
            for ((id, value) in fieldValues) {
                builder.setValue(id, value)
            }
            builder.build()
        }
    }

    @RequiresApi(Build.VERSION_CODES.TIRAMISU)
    private fun buildDatasetTiramisu(
        fieldValues: List<Pair<AutofillId, AutofillValue?>>,
        remoteView: RemoteViews,
    ): Dataset {
        val presentations = Presentations.Builder()
            .setMenuPresentation(remoteView)
            .build()
        val builder = Dataset.Builder(presentations)
        for ((id, value) in fieldValues) {
            builder.setValue(id, value)
        }
        return builder.build()
    }

    private fun traverse(
        node: AssistStructure.ViewNode?,
        out: MutableList<MatchedNode>,
        onWebDomain: (String?) -> Unit,
    ) {
        if (node == null) return
        onWebDomain(node.webDomain)
        val autofillId = node.autofillId
        if (autofillId != null) {
            val attrs = node.htmlInfo?.attributes
            var htmlType: String? = null
            var htmlName: String? = null
            var htmlAutocomplete: String? = null
            if (attrs != null) {
                for (pair in attrs) {
                    when (pair.first?.lowercase()) {
                        "type" -> htmlType = pair.second
                        "name" -> htmlName = pair.second
                        "autocomplete" -> htmlAutocomplete = pair.second
                    }
                }
            }
            val kind = SmartAutofillClassifier.classify(
                NodeSignal(
                    autofillHints = node.autofillHints?.toList() ?: emptyList(),
                    inputType = node.inputType,
                    htmlTag = node.htmlInfo?.tag,
                    htmlType = htmlType,
                    htmlName = htmlName,
                    htmlAutocomplete = htmlAutocomplete,
                    idEntry = node.idEntry,
                    hint = node.hint,
                    text = node.text?.toString(),
                    contentDescription = node.contentDescription?.toString(),
                    isFocused = node.isFocused,
                ),
            )
            if (kind != AutofillFieldKind.NONE) {
                out.add(
                    MatchedNode(
                        id = autofillId,
                        kind = kind,
                        currentValue = node.autofillValue?.textValue?.toString()
                            ?: node.text?.toString(),
                    ),
                )
            }
        }
        for (i in 0 until node.childCount) {
            traverse(node.getChildAt(i), out, onWebDomain)
        }
    }

    companion object {
        const val PREFS_NAME = "openvault_native_prefs"

        // Strictly in-RAM autofill snapshots; never persisted as plaintext to SharedPreferences.
        @Volatile
        var ramAutofillSnapshotJson: String = "[]"

        @Volatile
        var ramPendingAutofillSaveJson: String? = null

        /** Diagnostic only (count, never contents) for the status channel. */
        fun ramAutofillSnapshotEntryCount(): Int =
            runCatching { JSONArray(ramAutofillSnapshotJson).length() }
                .getOrDefault(0)
    }
}
