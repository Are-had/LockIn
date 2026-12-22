package dev.personal.lockin

import android.content.Context
import android.graphics.PixelFormat
import android.view.WindowManager

class BlockScreen(private val context: Context, private val home: () -> Unit) {
    private val manager = context.getSystemService(WindowManager::class.java)
    private var root: FocusLayout? = null
    val showing get() = root != null

    fun show(label: String, end: Long, message: String, theme: String) {
        if (!showing) {
            val view = FocusLayout(context,theme,"Blocked")
            view.blocked(label,home)
            val params = WindowManager.LayoutParams(-1,-1,
                WindowManager.LayoutParams.TYPE_ACCESSIBILITY_OVERLAY,
                WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE,PixelFormat.OPAQUE)
            params.title = "LockIn focus"
            try {
                manager.addView(view,params)
                root = view
            } catch (_: WindowManager.BadTokenException) {
                return
            }
        }
        root?.update(System.currentTimeMillis(),end,message,"Available at")
    }

    fun hide() {
        root?.let { manager.removeViewImmediate(it) }
        root = null
    }
}
