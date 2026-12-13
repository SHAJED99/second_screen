package com.tabbridge.usbviewer;

import android.app.Activity;
import android.os.Bundle;

/** The launcher never accepts tunnel credentials or starts a stream. */
public final class HomeActivity extends Activity {
    @Override protected void onCreate(Bundle state) {
        super.onCreate(state);
        getWindow().setBackgroundDrawable(new android.graphics.drawable.ColorDrawable(0xFF142341));
        setContentView(R.layout.home);
    }
}
