package com.huittickets.app

import android.content.ActivityNotFoundException
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.provider.CalendarContract
import android.provider.Settings
import android.view.WindowManager.LayoutParams
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.StandardMethodCodec

class MainActivity : FlutterActivity() {
    private var liens: MethodChannel? = null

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
                    else -> rend.notImplemented()
                }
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
