package com.huittickets.app

import android.app.KeyguardManager
import android.content.ActivityNotFoundException
import android.content.Intent
import android.hardware.biometrics.BiometricManager.Authenticators
import android.hardware.biometrics.BiometricPrompt
import android.net.Uri
import android.os.Build
import android.os.CancellationSignal
import android.provider.CalendarContract
import android.provider.Settings
import android.view.WindowManager.LayoutParams
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.StandardMethodCodec

class MainActivity : FlutterActivity() {
    private var liens: MethodChannel? = null

    /// La réponse attendue après l'écran de déverrouillage du téléphone.
    private var verrou: MethodChannel.Result? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val messager = flutterEngine.dartExecutor.binaryMessenger
        MethodChannel(messager, "8tickets/ecran").setMethodCallHandler { appel, rend ->
            val oui = appel.arguments as? Boolean
            when {
                oui == null -> rend.notImplemented()
                // Luminosité au maximum et écran allumé tant qu'un billet est montré.
                // Le réglage ne vaut que pour cette fenêtre : Android le rend tout seul ailleurs.
                appel.method == "pleinFeu" -> {
                    window.attributes = window.attributes.apply {
                        screenBrightness =
                            if (oui) LayoutParams.BRIGHTNESS_OVERRIDE_FULL
                            else LayoutParams.BRIGHTNESS_OVERRIDE_NONE
                    }
                    drapeau(LayoutParams.FLAG_KEEP_SCREEN_ON, oui)
                    rend.success(true)
                }
                // Ni capture, ni enregistrement, ni aperçu dans la liste des apps.
                appel.method == "proteger" -> {
                    drapeau(LayoutParams.FLAG_SECURE, oui)
                    rend.success(false)
                }
                appel.method == "reglages" -> {
                    val page =
                        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O)
                            Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS)
                                .putExtra(Settings.EXTRA_APP_PACKAGE, packageName)
                        else
                            Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS)
                                .setData(Uri.fromParts("package", packageName, null))
                    startActivity(page)
                    rend.success(true)
                }
                else -> rend.notImplemented()
            }
        }
        liens = MethodChannel(messager, "8tickets/liens").apply {
            setMethodCallHandler { appel, rend ->
                when (appel.method) {
                    // Le lien qui a ouvert l'app, une seule fois.
                    "depart" -> rend.success(lien(intent)).also { intent?.data = null }
                    "partager" -> rend.success(
                        lancer(
                            Intent.createChooser(
                                Intent(Intent.ACTION_SEND).setType("text/plain")
                                    .putExtra(Intent.EXTRA_SUBJECT, appel.argument<String>("titre"))
                                    .putExtra(Intent.EXTRA_TEXT, appel.argument<String>("texte")),
                                null,
                            ),
                        ),
                    )
                    // L'agenda s'ouvre rempli : c'est la personne qui enregistre, sans autorisation.
                    "agenda" -> rend.success(
                        lancer(
                            Intent(Intent.ACTION_INSERT, CalendarContract.Events.CONTENT_URI)
                                .putExtra(CalendarContract.Events.TITLE, appel.argument<String>("titre"))
                                .putExtra(
                                    CalendarContract.Events.EVENT_LOCATION, appel.argument<String>("lieu"))
                                .putExtra(CalendarContract.Events.DESCRIPTION, appel.argument<String>("note"))
                                .putExtra(
                                    CalendarContract.EXTRA_EVENT_BEGIN_TIME,
                                    appel.argument<Number>("debut")!!.toLong(),
                                ),
                        ),
                    )
                    "version" -> rend.success(
                        packageManager.getPackageInfo(packageName, 0).versionName)
                    else -> rend.notImplemented()
                }
            }
        }
        MethodChannel(messager, "8tickets/verrou").setMethodCallHandler { appel, rend ->
            when (appel.method) {
                "possible" -> rend.success(gardien.isDeviceSecure)
                "demander" -> demander(appel.arguments as? String ?: "8Tickets", rend)
                else -> rend.notImplemented()
            }
        }
        // La puce peut prendre une seconde : jamais sur le fil de l'écran.
        MethodChannel(
            messager, "8tickets/cle", StandardMethodCodec.INSTANCE,
            messager.makeBackgroundTaskQueue(),
        ).setMethodCallHandler { appel, rend ->
            try {
                when (appel.method) {
                    "publique" -> rend.success(Cle.publique())
                    "signer" -> rend.success(Cle.signer(appel.arguments as String))
                    else -> rend.notImplemented()
                }
            } catch (e: Exception) {
                rend.error("cle", e.message, null)
            }
        }
    }

    private val gardien get() = getSystemService(KeyguardManager::class.java)

    /// Visage, empreinte ou code du téléphone. Répond « ok », « non », ou « sans »
    /// quand le téléphone n'a plus de verrouillage : personne ne doit rester bloqué.
    private fun demander(titre: String, rend: MethodChannel.Result) {
        if (verrou != null) return rend.success("non")
        if (!gardien.isDeviceSecure) return rend.success("sans")
        verrou = rend
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.R) return demanderCode(titre)
        try {
            BiometricPrompt.Builder(this)
                .setTitle(titre)
                .setAllowedAuthenticators(
                    Authenticators.BIOMETRIC_WEAK or Authenticators.DEVICE_CREDENTIAL)
                .build()
                .authenticate(
                    CancellationSignal(), mainExecutor,
                    object : BiometricPrompt.AuthenticationCallback() {
                        override fun onAuthenticationSucceeded(r: BiometricPrompt.AuthenticationResult) =
                            repondre("ok")

                        override fun onAuthenticationError(code: Int, texte: CharSequence) = when (code) {
                            BiometricPrompt.BIOMETRIC_ERROR_USER_CANCELED,
                            BiometricPrompt.BIOMETRIC_ERROR_CANCELED,
                            BiometricPrompt.BIOMETRIC_ERROR_TIMEOUT -> repondre("non")
                            // Capteur en panne ou bloqué : il reste le code.
                            else -> demanderCode(titre)
                        }
                    },
                )
        } catch (e: Exception) {
            demanderCode(titre)
        }
    }

    @Suppress("DEPRECATION")
    private fun demanderCode(titre: String) {
        val page = gardien.createConfirmDeviceCredentialIntent(titre, null)
            ?: return repondre("sans")
        try {
            startActivityForResult(page, VERROU)
        } catch (e: ActivityNotFoundException) {
            repondre("sans")
        }
    }

    private fun repondre(quoi: String) {
        verrou?.success(quoi)
        verrou = null
    }

    @Deprecated("Deprecated in Java")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (requestCode == VERROU) repondre(if (resultCode == RESULT_OK) "ok" else "non")
        else super.onActivityResult(requestCode, resultCode, data)
    }

    private companion object {
        const val VERROU = 8108
    }

    /// L'app était déjà ouverte.
    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        lien(intent)?.let { liens?.invokeMethod("lien", it) }
    }

    /// Rouverte depuis la liste des apps, elle ne rejoue pas un vieux lien.
    private fun lien(de: Intent?): String? =
        if (de == null || de.flags and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY != 0) null
        else de.data?.takeIf { it.scheme == "https" }?.toString()

    private fun lancer(page: Intent) = try {
        startActivity(page)
        true
    } catch (e: ActivityNotFoundException) {
        false
    }

    private fun drapeau(lequel: Int, oui: Boolean) =
        if (oui) window.addFlags(lequel) else window.clearFlags(lequel)
}
