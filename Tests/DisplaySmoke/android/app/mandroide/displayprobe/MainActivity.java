package app.mandroide.displayprobe;

import android.app.Activity;
import android.os.Bundle;
import android.view.WindowManager;
import android.widget.LinearLayout;
import android.widget.TextView;
import android.widget.EditText;
import android.widget.Button;
import android.content.Intent;
import android.text.Editable;
import android.text.TextWatcher;
import android.util.Base64;
import android.util.Log;
import java.nio.charset.StandardCharsets;

public final class MainActivity extends Activity {
    private EditText input;
    @Override public void onCreate(Bundle state) {
        super.onCreate(state);
        getWindow().addFlags(WindowManager.LayoutParams.FLAG_SECURE);
        LinearLayout layout = new LinearLayout(this);
        layout.setOrientation(LinearLayout.VERTICAL);
        layout.setPadding(40, 60, 40, 40);
        layout.setBackgroundColor(0xff2fbf96);
        TextView label = new TextView(this);
        label.setText("MandroidE · SECURE display probe");
        label.setTextSize(22);
        layout.addView(label);
        input = new EditText(this);
        input.setHint("Keyboard / clipboard test");
        input.addTextChangedListener(new TextWatcher() {
            @Override public void beforeTextChanged(CharSequence text, int start, int count, int after) {}
            @Override public void onTextChanged(CharSequence text, int start, int before, int count) {
                Log.i("MandroidEDisplayProbe", "TEXT_BASE64=" + Base64.encodeToString(text.toString().getBytes(StandardCharsets.UTF_8), Base64.NO_WRAP));
            }
            @Override public void afterTextChanged(Editable text) {}
        });
        layout.addView(input);
        Button button = new Button(this);
        button.setText("Button works");
        button.setOnClickListener(new android.view.View.OnClickListener() {
            @Override public void onClick(android.view.View view) { button.setText("Clicked"); }
        });
        layout.addView(button);
        setContentView(layout);
        applyRegressionIntent(getIntent());
    }
    @Override protected void onNewIntent(Intent intent) {
        super.onNewIntent(intent);
        setIntent(intent);
        applyRegressionIntent(intent);
    }
    private void applyRegressionIntent(Intent intent) {
        if (intent != null && intent.hasExtra("regressionText")) {
            input.requestFocus();
            input.setText(intent.getStringExtra("regressionText"));
            input.selectAll();
        }
    }
}
