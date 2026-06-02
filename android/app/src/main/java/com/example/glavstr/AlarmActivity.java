package com.example.glavstr;

import android.app.Activity;
import android.content.Intent;
import android.os.Build;
import android.os.Bundle;
import android.view.Gravity;
import android.view.WindowManager;
import android.widget.Button;
import android.widget.LinearLayout;
import android.widget.TextView;

public class AlarmActivity extends Activity {
    @Override
    protected void onCreate(Bundle savedInstanceState) {
        super.onCreate(savedInstanceState);
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O_MR1) {
            setShowWhenLocked(true);
            setTurnScreenOn(true);
        } else {
            getWindow().addFlags(
                WindowManager.LayoutParams.FLAG_SHOW_WHEN_LOCKED |
                WindowManager.LayoutParams.FLAG_TURN_SCREEN_ON |
                WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON
            );
        }
        String label = getIntent().getStringExtra("label");
        if (label == null || label.isEmpty()) label = "Будильник";
        LinearLayout layout = new LinearLayout(this);
        layout.setOrientation(LinearLayout.VERTICAL);
        layout.setGravity(Gravity.CENTER);
        layout.setPadding(48, 48, 48, 48);
        TextView title = new TextView(this);
        title.setText(label);
        title.setTextSize(36);
        title.setGravity(Gravity.CENTER);
        Button stop = new Button(this);
        stop.setText("Остановить");
        stop.setOnClickListener(view -> stopAlarm());
        layout.addView(title);
        layout.addView(stop);
        setContentView(layout);
    }

    @Override
    public void onBackPressed() {
        stopAlarm();
    }

    private void stopAlarm() {
        stopService(new Intent(this, AlarmRingingService.class));
        finish();
    }
}
