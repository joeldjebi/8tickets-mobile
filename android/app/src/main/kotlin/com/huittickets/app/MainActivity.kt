package com.huittickets.app

import android.content.Intent
import android.net.Uri
import android.os.Build
import android.provider.Settings
import android.view.WindowManager.LayoutParams
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.StandardMethodCodec

class MainActivity : FlutterActivity() {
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

    private fun drapeau(lequel: Int, oui: Boolean) =
        if (oui) window.addFlags(lequel) else window.clearFlags(lequel)
}
