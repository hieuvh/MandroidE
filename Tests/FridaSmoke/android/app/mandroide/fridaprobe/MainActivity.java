package app.mandroide.fridaprobe;

import android.app.Activity;
import android.os.Bundle;
import android.os.Handler;
import android.os.Looper;
import android.util.Log;
import android.widget.TextView;

public final class MainActivity extends Activity {
    private final Handler handler = new Handler(Looper.getMainLooper());
    private TextView text;
    private int counter;
    private final Runnable tick = new Runnable() {
        @Override public void run() {
            String value = Probe.token + ":" + (++counter);
            String result = Probe.marker(value);
            Probe.lastResult = result;
            text.setText("MandroidE Frida Probe\n" + result);
            Log.i("MandroidEFridaProbe", result);
            handler.postDelayed(this, 500);
        }
    };

    @Override public void onCreate(Bundle state) {
        super.onCreate(state);
        text = new TextView(this);
        text.setTextSize(20);
        text.setPadding(24, 48, 24, 24);
        setContentView(text);
        handler.post(tick);
    }

    @Override public void onDestroy() {
        handler.removeCallbacks(tick);
        super.onDestroy();
    }
}
