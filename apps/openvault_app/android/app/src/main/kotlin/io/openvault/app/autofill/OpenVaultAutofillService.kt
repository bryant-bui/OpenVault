package io.openvault.app.autofill

import android.app.assist.AssistStructure
import android.content.Context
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
        val latest = request.fillContexts.lastOrNull() ?: run {
            callback.onSuccess(null)
            return
        }
        val structure = latest.structure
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
            if (warningId != null) {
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
            val matches = (currentHost.isNotEmpty() &&
                (currentHost.equals(domain, ignoreCase = true) ||
                    currentHost.endsWith(".$domain", ignoreCase = true))) ||
                obj.optString("packageName").equals(targetPackage, ignoreCase = true)
            if (!matches) continue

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

        callback.onSuccess(if (matchedDatasets > 0 || !isNeverSave) responseBuilder.build() else null)
    }

    override fun onSaveRequest(request: SaveRequest, callback: SaveCallback) {
        val latest = request.fillContexts.lastOrNull() ?: run {
            callback.onSuccess()
            return
        }
        val nodes = mutableListOf<MatchedNode>()
        var webDomain: String? = null
        val structure = latest.structure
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
        node: AssistStructure.ViewNode,
        out: MutableList<MatchedNode>,
        onWebDomain: (String?) -> Unit,
    ) {
        onWebDomain(node.webDomain)
        val autofillId = node.autofillId
        if (autofillId != null) {
            val attrs = node.htmlInfo?.attributes
            var htmlType: String? = null
            var htmlName: String? = null
            var htmlAutocomplete: String? = null
            if (attrs != null) {
                for (pair in attrs) {
                    when (pair.first.lowercase()) {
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
    }
}
