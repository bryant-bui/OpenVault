package io.openvault.app.passkey

import android.os.Build
import android.os.CancellationSignal
import android.os.OutcomeReceiver
import androidx.annotation.RequiresApi
import androidx.credentials.exceptions.ClearCredentialException
import androidx.credentials.exceptions.CreateCredentialException
import androidx.credentials.exceptions.GetCredentialException
import androidx.credentials.provider.BeginCreateCredentialRequest
import androidx.credentials.provider.BeginCreateCredentialResponse
import androidx.credentials.provider.BeginGetCredentialRequest
import androidx.credentials.provider.BeginGetCredentialResponse
import androidx.credentials.provider.CredentialProviderService
import androidx.credentials.provider.ProviderClearCredentialStateRequest

/**
 * Credential Manager provider registration (Android 14+).
 *
 * Honest limit: real passkey support is NOT implemented yet. There is no
 * FIDO2/WebAuthn create/get signing here, no access to the decrypted
 * vault from this service, and MainActivity does not set a credential
 * result. The previous implementation returned a fake
 * "OpenVault Passkey" entry whose PendingIntent just opened the app, so
 * selecting it could never complete a sign-in.
 *
 * Until signing is implemented, both begin-phase callbacks return an
 * empty response: the provider is discoverable and can be enabled in
 * Settings (see res/xml/credential_provider.xml), but it offers no
 * entries instead of pretending to hold passkeys it cannot use.
 */
@RequiresApi(Build.VERSION_CODES.UPSIDE_DOWN_CAKE)
class OpenVaultCredentialProviderService : CredentialProviderService() {

    override fun onBeginGetCredentialRequest(
        request: BeginGetCredentialRequest,
        cancellationSignal: CancellationSignal,
        callback: OutcomeReceiver<BeginGetCredentialResponse, GetCredentialException>,
    ) {
        // TODO(passkey): when FIDO2 get-assertion signing exists, return
        // one PublicKeyCredentialEntry per stored passkey matching the
        // request's RP ID, with a PendingIntent to an unlock activity
        // that sets the signed response as its result.
        runCatching { callback.onResult(BeginGetCredentialResponse.Builder().build()) }
    }

    override fun onBeginCreateCredentialRequest(
        request: BeginCreateCredentialRequest,
        cancellationSignal: CancellationSignal,
        callback: OutcomeReceiver<BeginCreateCredentialResponse, CreateCredentialException>,
    ) {
        // TODO(passkey): when FIDO2 create/attestation exists, return a
        // CreateEntry whose activity generates and stores the key pair
        // in the encrypted vault and sets the attestation as its result.
        runCatching { callback.onResult(BeginCreateCredentialResponse.Builder().build()) }
    }

    override fun onClearCredentialStateRequest(
        request: ProviderClearCredentialStateRequest,
        cancellationSignal: CancellationSignal,
        callback: OutcomeReceiver<Void?, ClearCredentialException>,
    ) {
        runCatching { callback.onResult(null) }
    }
}
