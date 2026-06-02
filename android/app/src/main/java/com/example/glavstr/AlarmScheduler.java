package com.example.glavstr;

import android.app.AlarmManager;
import android.app.PendingIntent;
import android.content.Context;
import android.content.Intent;
import android.net.Uri;
import android.os.Build;
import android.provider.Settings;

import org.json.JSONArray;
import org.json.JSONObject;

import java.util.Calendar;

public final class AlarmScheduler {
    private static final String PREFS = "mishpol_native_alarms";
    private static final String ALARMS_KEY = "alarms_json";

    private AlarmScheduler() {}

    public static boolean canScheduleExactAlarms(Context context) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.S) return true;
        AlarmManager manager = (AlarmManager) context.getSystemService(Context.ALARM_SERVICE);
        return manager.canScheduleExactAlarms();
    }

    public static void openExactAlarmSettings(Context context) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.S) return;
        Intent intent = new Intent(Settings.ACTION_REQUEST_SCHEDULE_EXACT_ALARM);
        intent.setData(Uri.parse("package:" + context.getPackageName()));
        intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK);
        context.startActivity(intent);
    }

    public static void sync(Context context, String alarmsJson) {
        cancelStored(context);
        context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
            .edit().putString(ALARMS_KEY, alarmsJson).apply();
        rescheduleAll(context);
    }

    public static void rescheduleAll(Context context) {
        try {
            JSONArray alarms = storedAlarms(context);
            for (int index = 0; index < alarms.length(); index++) {
                JSONObject alarm = alarms.getJSONObject(index);
                if (alarm.optBoolean("enabled", true)) schedule(context, alarm);
            }
        } catch (Exception ignored) {}
    }

    public static void rescheduleById(Context context, int id) {
        try {
            JSONArray alarms = storedAlarms(context);
            for (int index = 0; index < alarms.length(); index++) {
                JSONObject alarm = alarms.getJSONObject(index);
                if (alarm.optInt("id") == id && alarm.optBoolean("enabled", true)) {
                    schedule(context, alarm);
                    return;
                }
            }
        } catch (Exception ignored) {}
    }

    private static JSONArray storedAlarms(Context context) throws Exception {
        String json = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
            .getString(ALARMS_KEY, "[]");
        return new JSONArray(json);
    }

    private static void cancelStored(Context context) {
        try {
            JSONArray alarms = storedAlarms(context);
            for (int index = 0; index < alarms.length(); index++) {
                cancel(context, alarms.getJSONObject(index).optInt("id"));
            }
        } catch (Exception ignored) {}
    }

    private static void cancel(Context context, int id) {
        AlarmManager manager = (AlarmManager) context.getSystemService(Context.ALARM_SERVICE);
        manager.cancel(triggerIntent(context, id, null));
    }

    private static void schedule(Context context, JSONObject alarm) throws Exception {
        int id = alarm.getInt("id");
        long triggerAt = nextTrigger(alarm);
        AlarmManager manager = (AlarmManager) context.getSystemService(Context.ALARM_SERVICE);
        PendingIntent trigger = triggerIntent(context, id, alarm.optString("label", "Будильник"));
        if (canScheduleExactAlarms(context)) {
            Intent show = new Intent(context, MainActivity.class);
            PendingIntent showIntent = PendingIntent.getActivity(
                context, id + 1000000, show,
                PendingIntent.FLAG_UPDATE_CURRENT | PendingIntent.FLAG_IMMUTABLE
            );
            manager.setAlarmClock(new AlarmManager.AlarmClockInfo(triggerAt, showIntent), trigger);
        } else if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            manager.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, triggerAt, trigger);
        } else {
            manager.set(AlarmManager.RTC_WAKEUP, triggerAt, trigger);
        }
    }

    private static PendingIntent triggerIntent(Context context, int id, String label) {
        Intent intent = new Intent(context, AlarmReceiver.class);
        intent.setAction("com.example.glavstr.ALARM_TRIGGER");
        intent.putExtra("alarm_id", id);
        if (label != null) intent.putExtra("label", label);
        return PendingIntent.getBroadcast(
            context, id, intent,
            PendingIntent.FLAG_UPDATE_CURRENT | PendingIntent.FLAG_IMMUTABLE
        );
    }

    private static long nextTrigger(JSONObject alarm) throws Exception {
        int hour = alarm.getInt("hour");
        int minute = alarm.getInt("minute");
        JSONArray days = alarm.optJSONArray("days");
        Calendar now = Calendar.getInstance();
        for (int offset = 0; offset <= 7; offset++) {
            Calendar candidate = (Calendar) now.clone();
            candidate.add(Calendar.DAY_OF_YEAR, offset);
            candidate.set(Calendar.HOUR_OF_DAY, hour);
            candidate.set(Calendar.MINUTE, minute);
            candidate.set(Calendar.SECOND, 0);
            candidate.set(Calendar.MILLISECOND, 0);
            int flutterWeekday = ((candidate.get(Calendar.DAY_OF_WEEK) + 5) % 7) + 1;
            if ((days == null || days.length() == 0 || contains(days, flutterWeekday))
                && candidate.after(now)) {
                return candidate.getTimeInMillis();
            }
        }
        Calendar fallback = (Calendar) now.clone();
        fallback.add(Calendar.DAY_OF_YEAR, 1);
        fallback.set(Calendar.HOUR_OF_DAY, hour);
        fallback.set(Calendar.MINUTE, minute);
        fallback.set(Calendar.SECOND, 0);
        fallback.set(Calendar.MILLISECOND, 0);
        return fallback.getTimeInMillis();
    }

    private static boolean contains(JSONArray days, int value) {
        for (int index = 0; index < days.length(); index++) {
            if (days.optInt(index) == value) return true;
        }
        return false;
    }
}
