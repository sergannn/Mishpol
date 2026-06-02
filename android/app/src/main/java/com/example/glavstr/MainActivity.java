package com.example.glavstr;

import android.Manifest;
import android.app.AlarmManager;
import android.content.pm.PackageManager;
import android.os.Build;

import androidx.annotation.NonNull;
import androidx.core.app.ActivityCompat;
import androidx.core.content.ContextCompat;

import io.flutter.embedding.android.FlutterActivity;
import io.flutter.embedding.engine.FlutterEngine;
import io.flutter.plugin.common.MethodChannel;

public class MainActivity extends FlutterActivity {
    private static final String CHANNEL = "mishpol/android_alarms";
    private static final int NOTIFICATION_PERMISSION_REQUEST = 901;

    @Override
    public void configureFlutterEngine(@NonNull FlutterEngine flutterEngine) {
        super.configureFlutterEngine(flutterEngine);
        new MethodChannel(flutterEngine.getDartExecutor().getBinaryMessenger(), CHANNEL)
            .setMethodCallHandler((call, result) -> {
                switch (call.method) {
                    case "syncAlarms":
                        AlarmScheduler.sync(this, (String) call.argument("alarms"));
                        result.success(AlarmScheduler.canScheduleExactAlarms(this));
                        break;
                    case "canScheduleExactAlarms":
                        result.success(AlarmScheduler.canScheduleExactAlarms(this));
                        break;
                    case "openExactAlarmSettings":
                        AlarmScheduler.openExactAlarmSettings(this);
                        result.success(null);
                        break;
                    case "requestNotificationPermission":
                        requestNotificationPermission();
                        result.success(null);
                        break;
                    default:
                        result.notImplemented();
                }
            });
    }

    private void requestNotificationPermission() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU &&
            ContextCompat.checkSelfPermission(this, Manifest.permission.POST_NOTIFICATIONS)
                != PackageManager.PERMISSION_GRANTED) {
            ActivityCompat.requestPermissions(
                this,
                new String[] {Manifest.permission.POST_NOTIFICATIONS},
                NOTIFICATION_PERMISSION_REQUEST
            );
        }
    }
}
