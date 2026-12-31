package eu.equitensa.equitensa

import android.os.Build
import android.os.Bundle
import io.flutter.embedding.android.FlutterActivity

class MainActivity : FlutterActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            // Flutter paints the same mark on its first frame. Avoid animating it twice.
            splashScreen.setOnExitAnimationListener { splash -> splash.remove() }
        }
    }
}
