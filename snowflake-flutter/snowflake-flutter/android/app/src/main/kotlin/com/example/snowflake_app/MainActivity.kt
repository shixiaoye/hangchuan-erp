package com.example.snowflake_app

import android.Manifest
import android.content.pm.PackageManager
import android.os.Build
import androidx.core.content.ContextCompat
import io.flutter.embedding.android.FlutterActivity

class MainActivity : FlutterActivity() {
    // 禁用 Flutter 自动 deep link 处理，避免极光推送点击时
    // intent.data 被误当成 Flutter 路由导致打开 App 白屏（Flutter 3.29+ 默认开启）
    override fun shouldHandleDeeplinking(): Boolean {
        return false
    }

    override fun onResume() {
        super.onResume()
        // Android 13+（API 33+）极光推送通知需要运行时权限，否则通知栏被系统静默屏蔽
        // 首次启动自动弹窗请求；用户拒绝后系统不再重复打扰
        if (Build.VERSION.SDK_INT >= 33 &&
            ContextCompat.checkSelfPermission(this, Manifest.permission.POST_NOTIFICATIONS)
                != PackageManager.PERMISSION_GRANTED
        ) {
            requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), 1001)
        }
    }
}
