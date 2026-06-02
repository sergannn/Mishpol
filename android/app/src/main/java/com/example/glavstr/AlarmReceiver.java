package com.example.glavstr;

import android.content.BroadcastReceiver;
import android.content.Context;
import android.content.Intent;
import android.os.Build;

public class AlarmReceiver extends BroadcastReceiver {
    @Override
    public void onReceive(Context context, Intent intent) {
        int id = intent.getIntExtra("alarm_id", 0);
        AlarmScheduler.rescheduleById(context, id);
        Intent service = new Intent(context, AlarmRingingService.class);
        service.putExtra("alarm_id", id);
        service.putExtra("label", intent.getStringExtra("label"));
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            context.startForegroundService(service);
        } else {
            context.startService(service);
        }
    }
}
