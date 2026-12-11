package app.mandroide.gamingprobe;

import android.app.Activity;
import android.os.Bundle;
import android.view.MotionEvent;
import android.view.View;
import android.view.WindowManager;
import android.graphics.Canvas;
import android.graphics.Paint;
import org.json.JSONArray;
import org.json.JSONObject;
import java.io.File;
import java.io.FileOutputStream;

public final class MainActivity extends Activity {
    private final JSONArray events = new JSONArray();
    private int maximum = 0;
    private int active = 0;
    @Override public void onCreate(Bundle state) {
        super.onCreate(state);
        getWindow().addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON);
        setContentView(new View(this) {
            private final Paint paint = new Paint();
            @Override protected void onDraw(Canvas canvas) {
                canvas.drawColor(0xff163142);
                paint.setColor(0xff65efc1); paint.setTextSize(32);
                canvas.drawText("MandroidE · Multi-touch probe", 24, 60, paint);
                canvas.drawText("max=" + maximum + " active=" + active, 24, 110, paint);
            }
            @Override public boolean onTouchEvent(MotionEvent event) {
                try {
                    int action = event.getActionMasked();
                    int count = event.getPointerCount();
                    maximum = Math.max(maximum, count);
                    active = action == MotionEvent.ACTION_UP || action == MotionEvent.ACTION_CANCEL ? 0
                        : action == MotionEvent.ACTION_POINTER_UP ? count - 1 : count;
                    JSONObject entry = new JSONObject();
                    entry.put("action", action); entry.put("count", count);
                    JSONArray points = new JSONArray();
                    for (int i = 0; i < count; i++) {
                        JSONObject point = new JSONObject();
                        point.put("id", event.getPointerId(i));
                        point.put("x", event.getRawX(i)); point.put("y", event.getRawY(i));
                        points.put(point);
                    }
                    entry.put("points", points);
                    if (events.length() < 200) events.put(entry);
                    JSONObject result = new JSONObject();
                    result.put("maximum", maximum); result.put("active", active); result.put("events", events);
                    File file = new File(getFilesDir(), "state.json");
                    try (FileOutputStream out = new FileOutputStream(file)) { out.write(result.toString().getBytes("UTF-8")); }
                    invalidate();
                } catch (Exception e) { throw new RuntimeException(e); }
                return true;
            }
        });
    }
}
