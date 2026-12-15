package io.openvault.app.passkey

import android.app.PendingIntent
import android.content.Intent
import android.os.Build
import android.os.CancellationSignal
import android.os.OutcomeReceiver
import androidx.annotation.RequiresApi
import androidx.credentials.exceptions.ClearCredentialException
import androidx.credentials.exceptions.CreateCredentialException
import androidx.credentials.exceptions.GetCredentialException
import androidx.credentials.provider.BeginCreateCredentialRequest
import androidx.credentials.provider.BeginCreateCredentialResponse
import androidx.credentials.provider.BeginCreatePublicKeyCredentialRequest
import androidx.credentials.provider.BeginGetCredentialRequest
import androidx.credentials.provider.BeginGetCredentialResponse
import androidx.credentials.provider.BeginGetPublicKeyCredentialOption
import androidx.credentials.provider.CreateEntry
import androidx.credentials.provider.CredentialProviderService
import androidx.credentials.provider.ProviderClearCredentialStateRequest
import androidx.credentials.provider.PublicKeyCredentialEntry
import io.openvault.app.MainActivity

@RequiresApi(Build.VERSION_CODES.UPSIDE_DOWN_CAKE)
class OpenVaultCredentialProviderService : CredentialProviderService() {

    override fun onBeginGetCredentialRequest(
        request: BeginGetCredentialRequest,
        cancellationSignal: CancellationSignal,
        callback: OutcomeReceiver<BeginGetCredentialResponse, GetCredentialException>,
    ) {
        val responseBuilder = BeginGetCredentialResponse.Builder()
        val hasPasskeyOption = request.beginGetCredentialOptions
            .any { it is BeginGetPublicKeyCredentialOption }

        if (hasPasskeyOption) {
            val intent = Intent(this, MainActivity::class.java).apply {
                putExtra("passkey_action", "get")
            }
            val pendingIntent = PendingIntent.getActivity(
                this,
                1001,
                intent,
                PendingIntent.FLAG_MUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
            )
            val option = request.beginGetCredentialOptions
                .filterIsInstance<BeginGetPublicKeyCredentialOption>()
                .first()
            val entry = PublicKeyCredentialEntry.Builder(
                context = this,
                username = "OpenVault Passkey",
                pendingIntent = pendingIntent,
                beginGetPublicKeyCredentialOption = option,
            ).build()
            responseBuilder.addCredentialEntry(entry)
        }
        callback.onResult(responseBuilder.build())
    }

    override fun onBeginCreateCredentialRequest(
        request: BeginCreateCredentialRequest,
        cancellationSignal: CancellationSignal,
        callback: OutcomeReceiver<BeginCreateCredentialResponse, CreateCredentialException>,
    ) {
        val responseBuilder = BeginCreateCredentialResponse.Builder()
        if (request is BeginCreatePublicKeyCredentialRequest) {
            val intent = Intent(this, MainActivity::class.java).apply {
                putExtra("passkey_action", "create")
            }
            val pendingIntent = PendingIntent.getActivity(
                this,
                1002,
                intent,
                PendingIntent.FLAG_MUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
            )
            responseBuilder.addCreateEntry(
                CreateEntry.Builder(
                    accountName = "OpenVault Zero-Knowledge",
                    pendingIntent = pendingIntent,
                ).build(),
            )
        }
        callback.onResult(responseBuilder.build())
    }

    override fun onClearCredentialStateRequest(
        request: ProviderClearCredentialStateRequest,
        cancellationSignal: CancellationSignal,
        callback: OutcomeReceiver<Void?, ClearCredentialException>,
    ) {
        callback.onResult(null)
    }
}
