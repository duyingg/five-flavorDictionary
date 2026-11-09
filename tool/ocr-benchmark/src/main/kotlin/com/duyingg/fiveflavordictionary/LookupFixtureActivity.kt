package com.duyingg.fiveflavordictionary

import android.app.Activity
import android.content.pm.ActivityInfo
import android.content.res.Configuration
import android.os.Bundle
import android.text.InputType
import android.view.WindowManager
import android.widget.Button
import android.widget.EditText
import android.widget.LinearLayout
import android.widget.ScrollView
import android.widget.TextView

/** External deterministic content for exercising the installed production app.
 * No production services, shared preferences or test hooks are called here.
 */
class LookupFixtureActivity : Activity() {
    override fun onCreate(state: Bundle?) {
        super.onCreate(state)
        if (intent.getBooleanExtra("secure", false)) {
            window.addFlags(WindowManager.LayoutParams.FLAG_SECURE)
        }
        val body = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            setPadding(24, 48, 24, 24)
            setBackgroundColor(0xfffaf7ef.toInt())
        }
        fun text(value: String, size: Float = 30f) {
            body.addView(TextView(this).apply {
                text = value
                textSize = size
                setTextColor(0xff202520.toInt())
                setPadding(12, 20, 12, 20)
                setTextIsSelectable(true)
            }, LinearLayout.LayoutParams(-1, -2))
        }
        text("跨应用取字验证", 22f)
        text("春风又绿江南岸")
        text("明月何时照我还")
        text("五味字典")
        body.addView(EditText(this).apply {
            hint = "密码字段：应排除"
            inputType = InputType.TYPE_CLASS_TEXT or InputType.TYPE_TEXT_VARIATION_PASSWORD
            setText("绝密测试")
        }, LinearLayout.LayoutParams(-1, -2))
        body.addView(Button(this).apply {
            text = "旋转屏幕"
            setOnClickListener {
                requestedOrientation = if (resources.configuration.orientation == Configuration.ORIENTATION_PORTRAIT)
                    ActivityInfo.SCREEN_ORIENTATION_LANDSCAPE else ActivityInfo.SCREEN_ORIENTATION_PORTRAIT
            }
        }, LinearLayout.LayoutParams(-1, -2))
        text(if (intent.getBooleanExtra("secure", false)) "受保护屏幕" else "普通屏幕", 18f)
        setContentView(ScrollView(this).apply { addView(body) })
        window.setSoftInputMode(WindowManager.LayoutParams.SOFT_INPUT_STATE_ALWAYS_HIDDEN)
    }
}
