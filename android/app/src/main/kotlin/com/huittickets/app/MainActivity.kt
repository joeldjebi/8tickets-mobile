package com.huittickets.app

import android.view.WindowManager.LayoutParams
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        // Luminosité au maximum et écran allumé tant qu'un billet est montré.
        // Le réglage ne vaut que pour cette fenêtre : Android le rend tout seul ailleurs.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "8tickets/ecran")
            .setMethodCallHandler { appel, rend ->
                val oui = appel.arguments as? Boolean
                if (appel.method != "pleinFeu" || oui == null) {
                    rend.notImplemented()
                    return@setMethodCallHandler
                }
                window.attributes = window.attributes.apply {
                    screenBrightness =
                        if (oui) LayoutParams.BRIGHTNESS_OVERRIDE_FULL
                        else LayoutParams.BRIGHTNESS_OVERRIDE_NONE
                }
                if (oui) window.addFlags(LayoutParams.FLAG_KEEP_SCREEN_ON)
                else window.clearFlags(LayoutParams.FLAG_KEEP_SCREEN_ON)
                rend.success(true)
            }
    }
}
