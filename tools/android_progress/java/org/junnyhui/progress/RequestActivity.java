package org.junnyhui.progress;

import android.app.Activity;
import android.content.Intent;
import android.os.Bundle;
import android.os.Handler;
import android.os.Looper;
import android.view.Gravity;
import android.widget.TextView;

/** Server activity. The transfer itself is always performed by the game's own UI. */
public final class RequestActivity extends Activity {
    private static final Object LOCK = new Object();
    private static RequestActivity active;
    private static boolean hasOpenedTitle, onTitle;
    private Wire request;
    private String caller;
    private boolean delivered;
    private final Handler main = new Handler(Looper.getMainLooper());
    private final Runnable startupLimit = new Runnable() {
        @Override public void run() {
            synchronized (LOCK) {
                if (active != RequestActivity.this || delivered) return;
                active = null;
            }
            respond("timeout");
        }
    };

    @Override protected void onCreate(Bundle saved) {
        super.onCreate(saved);
        setResult(RESULT_CANCELED);
        caller = getCallingPackage();
        Intent in = getIntent();
        if (saved != null || caller == null || in == null) {
            finish(); // never replay a transfer after process death
            return;
        }
        try {
            Bundle args = in.getExtras();
            if (in.getData() != null || in.getClipData() != null || args == null || args.size() != 1) {
                finish();
                return;
            }
            request = Wire.parse(args.getString(Wire.REQUEST));
        } catch (RuntimeException unsafeExtras) {
            finish();
            return;
        }
        if (request.error != null || !request.transfer()) {
            respond(request.error == null ? "ok" : request.error);
            return;
        }
        synchronized (LOCK) {
            if (active != null || (hasOpenedTitle && !onTitle)) {
                respond("busy");
                return;
            }
            active = this;
        }
        TextView label = new TextView(this);
        label.setGravity(Gravity.CENTER);
        label.setText("请在游戏主菜单确认进度操作");
        setContentView(label);
        main.postDelayed(startupLimit, 45000);
        try {
            // GodotApp uses singleInstancePerTask. Keep this result activity alive in
            // the caller's task and do not forward the external intent to the game.
            Intent game = new Intent().setClassName(getPackageName(), "com.godot.game.GodotApp");
            game.setFlags(Intent.FLAG_ACTIVITY_NEW_TASK | Intent.FLAG_ACTIVITY_SINGLE_TOP);
            startActivity(game);
        } catch (RuntimeException unavailable) {
            release();
            respond("failed");
        }
    }

    private void release() {
        main.removeCallbacks(startupLimit);
        synchronized (LOCK) {
            if (active == this) active = null;
        }
    }

    @Override protected void onDestroy() {
        release();
        super.onDestroy();
    }

    public static void titleVisible(boolean visible) {
        synchronized (LOCK) {
            hasOpenedTitle = true;
            onTitle = visible;
            if (!visible && active != null) completeLocked(null, active, "busy");
        }
    }

    /** Called from Godot's render thread. Only one caller can claim a request. */
    public static String poll() {
        synchronized (LOCK) {
            if (active == null || active.delivered || !onTitle) return "";
            active.delivered = true;
            return active.request.request();
        }
    }

    public static String requester() {
        synchronized (LOCK) {
            return active != null && active.delivered ? active.caller : "";
        }
    }

    public static void complete(Activity game, String id, String status) {
        synchronized (LOCK) {
            if (active == null || !active.delivered || !active.request.id.equals(id)) return;
            if ("needs_player".equals(status)) return;
            completeLocked(game, active, status);
        }
    }

    private static void completeLocked(final Activity game, final RequestActivity endpoint,
                                       final String status) {
        active = null;
        endpoint.main.post(new Runnable() {
            @Override public void run() {
                if (endpoint.isFinishing() || endpoint.isDestroyed()) return;
                endpoint.respond(status);
                if (game != null && game.hasWindowFocus() && game.getTaskId() != endpoint.getTaskId()) {
                    game.moveTaskToBack(true);
                }
            }
        });
    }

    private void respond(String status) {
        main.removeCallbacks(startupLimit);
        setResult(RESULT_OK, new Intent().putExtra(Wire.RESPONSE, request.result(status)));
        finish();
    }
}
