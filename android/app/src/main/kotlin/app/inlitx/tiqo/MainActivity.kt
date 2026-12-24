package app.inlitx.tiqo

import android.animation.AnimatorSet
import android.animation.ObjectAnimator
import android.app.UiModeManager
import android.content.Context
import android.content.res.Configuration
import android.graphics.drawable.ColorDrawable
import android.os.Build
import android.os.Bundle
import android.view.View
import android.view.animation.AccelerateInterpolator
import android.view.animation.DecelerateInterpolator
import android.window.SplashScreenView
import androidx.annotation.RequiresApi
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private var voice: TiqoVoice? = null
    private var live: TiqoLive? = null
    private var look: MethodChannel? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        paintWindow()
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) splashScreen.setOnExitAnimationListener(::leaveSplash)
    }

    /** La app ya está pintada debajo: Tiqo coge impulso, crece y deja paso. */
    @RequiresApi(Build.VERSION_CODES.S)
    private fun leaveSplash(splash: SplashScreenView) {
        val icon = splash.iconView
        if (icon == null || getSharedPreferences("tiqo_look", Context.MODE_PRIVATE).getBoolean("still", false)) {
            splash.remove()
            return
        }
        fun scale(from: Float, to: Float, time: Long, wait: Long = 0) = listOf(View.SCALE_X, View.SCALE_Y).map {
            ObjectAnimator.ofFloat(icon, it, from, to).apply {
                duration = time
                startDelay = wait
                interpolator = if (to < from) DecelerateInterpolator() else AccelerateInterpolator(1.6f)
            }
        }
        val fade = ObjectAnimator.ofFloat(splash, View.ALPHA, 1f, 0f).apply {
            duration = 220
            startDelay = 130
        }
        AnimatorSet().apply {
            playTogether(scale(1f, .9f, 110) + scale(.9f, 9f, 300, 110) + fade)
            start()
        }
        splash.postDelayed(splash::remove, 430)
    }

    /** Claro, oscuro o el del sistema. Se guarda para que la próxima vez la pantalla de arranque ya salga bien. */
    private fun setLook(mode: String) {
        val prefs = getSharedPreferences("tiqo_look", Context.MODE_PRIVATE)
        if (prefs.getString("mode", null) != mode) prefs.edit().putString("mode", mode).apply()
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            val night = when (mode) {
                "light" -> UiModeManager.MODE_NIGHT_NO
                "dark" -> UiModeManager.MODE_NIGHT_YES
                else -> UiModeManager.MODE_NIGHT_AUTO
            }
            (getSystemService(Context.UI_MODE_SERVICE) as? UiModeManager)?.setApplicationNightMode(night)
        }
        paintWindow()
    }

    private fun paintWindow() {
        val dark = when (getSharedPreferences("tiqo_look", Context.MODE_PRIVATE).getString("mode", null)) {
            "light" -> false
            "dark" -> true
            else -> resources.configuration.uiMode and Configuration.UI_MODE_NIGHT_MASK == Configuration.UI_MODE_NIGHT_YES
        }
        window.setBackgroundDrawable(ColorDrawable(if (dark) 0xFF0F0E0D.toInt() else 0xFFF3F1EE.toInt()))
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        voice = TiqoVoice(this, flutterEngine.dartExecutor.binaryMessenger)
        live = TiqoLive(applicationContext, flutterEngine.dartExecutor.binaryMessenger)
        look = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "tiqo/look").apply {
            setMethodCallHandler { call, result ->
                if (call.method == "set") {
                    setLook(call.arguments as? String ?: "system")
                    result.success(null)
                } else if (call.method == "still") {
                    getSharedPreferences("tiqo_look", Context.MODE_PRIVATE).edit().putBoolean("still", call.arguments == true).apply()
                    result.success(null)
                } else {
                    result.notImplemented()
                }
            }
        }
    }

    /** En «como el sistema», el fondo cambia con él sin reiniciar la app. */
    override fun onConfigurationChanged(newConfig: Configuration) {
        super.onConfigurationChanged(newConfig)
        paintWindow()
    }

    override fun onResume() {
        super.onResume()
        TiqoLive.inFront = true
    }

    override fun onPause() {
        TiqoLive.inFront = false
        super.onPause()
    }

    override fun onStop() {
        voice?.quiet()
        super.onStop()
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        voice?.close()
        voice = null
        live?.close()
        live = null
        look?.setMethodCallHandler(null)
        look = null
        super.cleanUpFlutterEngine(flutterEngine)
    }
}
