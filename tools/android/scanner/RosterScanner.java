package org.novalottery.scan;

import android.Manifest;
import android.app.Activity;
import android.app.Application;
import android.app.Dialog;
import android.content.Context;
import android.content.pm.PackageManager;
import android.graphics.ImageFormat;
import android.graphics.Matrix;
import android.graphics.SurfaceTexture;
import android.graphics.drawable.GradientDrawable;
import android.hardware.Camera;
import android.hardware.display.DisplayManager;
import android.os.Build;
import android.os.Bundle;
import android.os.Handler;
import android.os.HandlerThread;
import android.os.Looper;
import android.view.Gravity;
import android.view.TextureView;
import android.view.ViewGroup;
import android.view.Window;
import android.view.WindowInsets;
import android.view.WindowManager;
import android.widget.Button;
import android.widget.FrameLayout;
import android.widget.LinearLayout;
import android.widget.TextView;

import com.google.zxing.BinaryBitmap;
import com.google.zxing.PlanarYUVLuminanceSource;
import com.google.zxing.ReaderException;
import com.google.zxing.common.HybridBinarizer;
import com.google.zxing.qrcode.QRCodeReader;

import java.io.IOException;
import java.util.List;

/** Local camera bridge. Godot requests permission and validates the decoded text. */
@SuppressWarnings("deprecation")
public final class RosterScanner {
    private RosterScanner() {}

    private static volatile Session current;
    private static Handler worker;
    private static String result = "";

    public static synchronized void start(Activity activity) {
        stop();
        result = "";
        if (activity == null) {
            result = "error:无法打开扫码界面";
            return;
        }
        // Serialize camera open, frame processing and release even across rapid restarts.
        if (worker == null) {
            HandlerThread thread = new HandlerThread("NOVA scanner");
            thread.start();
            worker = new Handler(thread.getLooper());
        }
        Session session = new Session(activity, worker);
        current = session;
        session.ui.post(session::show);
    }

    public static synchronized String poll() {
        String value = result;
        result = "";
        return value;
    }

    public static synchronized void stop() {
        if (current != null) finish(current, "cancel");
    }

    private static synchronized void finish(Session session, String value) {
        if (current != session) return;
        current = null;
        result = value;
        session.ui.post(session::dismiss);
        session.cameraThread.post(() -> {
            session.release();
            synchronized (RosterScanner.class) {
                if (current == null && worker == session.cameraThread) {
                    worker.getLooper().quitSafely();
                    worker = null;
                }
            }
        });
    }

    // NV21 starts with a packed Y plane. The central square matches the preview
    // in every orientation. ZXing locates the QR finder patterns at any angle.
    static String decode(byte[] yuv, int width, int height) {
        if (yuv == null || width <= 0 || height <= 0 || (long) width * height > yuv.length) return "";
        int side = Math.min(width, height);
        PlanarYUVLuminanceSource image = new PlanarYUVLuminanceSource(yuv, width, height,
                (width - side) / 2, (height - side) / 2, side, side, false);
        try {
            return new QRCodeReader().decode(new BinaryBitmap(new HybridBinarizer(image))).getText();
        } catch (ReaderException | RuntimeException unreadable) {
            return "";
        }
    }

    private static final class Session implements TextureView.SurfaceTextureListener,
            Camera.PreviewCallback, Application.ActivityLifecycleCallbacks, DisplayManager.DisplayListener {
        private static final String PERMISSION = "error:请在系统设置中允许 NOVA 使用相机";
        private static final String UNAVAILABLE = "error:相机不可用，请关闭其他相机应用后重试";
        private final Activity activity;
        private final Handler ui = new Handler(Looper.getMainLooper());
        private final Handler cameraThread;
        private final Runnable timeout = () -> finish(this, "error:未收到相机画面，请重新扫码");
        private Dialog dialog;
        private TextureView preview;
        private DisplayManager displays;
        // Camera state is confined to the Looper on which Camera.open runs.
        private Camera camera;
        private int sensor, width, height, lastAngle = -1;

        Session(Activity activity, Handler worker) {
            this.activity = activity;
            this.cameraThread = worker;
        }

        private int dp(int value) {
            return Math.round(value * activity.getResources().getDisplayMetrics().density);
        }

        private void label(LinearLayout layout, String text, int color, int sp) {
            TextView view = new TextView(activity);
            view.setText(text);
            view.setTextSize(sp);
            view.setTextColor(color);
            view.setGravity(Gravity.CENTER);
            layout.addView(view);
        }

        void show() {
            if (current != this) return;
            try {
                if (activity.isFinishing() || activity.isDestroyed()) {
                    finish(this, "cancel");
                    return;
                }
                if (activity.checkSelfPermission(Manifest.permission.CAMERA) != PackageManager.PERMISSION_GRANTED) {
                    finish(this, PERMISSION);
                    return;
                }
                dialog = new Dialog(activity, android.R.style.Theme_Material_NoActionBar) {
                    private boolean focused;
                    @Override public void onWindowFocusChanged(boolean hasFocus) {
                        super.onWindowFocusChanged(hasFocus);
                        if (focused && !hasFocus) finish(Session.this, "cancel");
                        focused = hasFocus;
                    }
                };
                dialog.setOnDismissListener(d -> finish(this, "cancel"));
                Window window = dialog.getWindow();
                window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON |
                        WindowManager.LayoutParams.FLAG_SECURE | WindowManager.LayoutParams.FLAG_HARDWARE_ACCELERATED);
                LinearLayout root = new LinearLayout(activity);
                root.setBackgroundColor(0xff090f21);
                root.setOrientation(LinearLayout.VERTICAL);
                root.setGravity(Gravity.CENTER);
                root.setPadding(dp(16), dp(8), dp(16), dp(8));
                if (Build.VERSION.SDK_INT >= 30) {
                    window.setDecorFitsSystemWindows(false);
                    root.setOnApplyWindowInsetsListener((view, insets) -> {
                        android.graphics.Insets safe = insets.getInsetsIgnoringVisibility(
                                WindowInsets.Type.systemBars() | WindowInsets.Type.displayCutout());
                        view.setPadding(safe.left + dp(16), safe.top + dp(8),
                                safe.right + dp(16), safe.bottom + dp(8));
                        return insets;
                    });
                }
                label(root, "N O V A   ·   扫码接收", 0xffffdb91, 20);
                label(root, "请对准电脑「名单库 → 扫码分享」的二维码", 0xffc2d3ef, 15);
                FrameLayout frame = new FrameLayout(activity) {
                    @Override protected void onMeasure(int w, int h) {
                        int side = Math.min(MeasureSpec.getSize(w), MeasureSpec.getSize(h));
                        int exact = MeasureSpec.makeMeasureSpec(side, MeasureSpec.EXACTLY);
                        super.onMeasure(exact, exact);
                    }
                };
                preview = new TextureView(activity);
                preview.setSurfaceTextureListener(this);
                frame.addView(preview);
                GradientDrawable border = new GradientDrawable();
                border.setColor(0x00000000);
                border.setStroke(dp(2), 0xffffdb91);
                frame.setForeground(border);
                LinearLayout.LayoutParams area = new LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, 0, 1);
                area.setMargins(0, dp(12), 0, dp(12));
                root.addView(frame, area);
                Button cancel = new Button(activity);
                cancel.setText("取消");
                cancel.setTextSize(17);
                cancel.setTextColor(0xfff1f5ff);
                cancel.setBackgroundTintList(android.content.res.ColorStateList.valueOf(0xff203454));
                cancel.setOnClickListener(v -> finish(this, "cancel"));
                root.addView(cancel, dp(180), dp(54));
                dialog.setContentView(root);
                window.setLayout(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.MATCH_PARENT);
                activity.getApplication().registerActivityLifecycleCallbacks(this);
                displays = (DisplayManager) activity.getSystemService(Context.DISPLAY_SERVICE);
                displays.registerDisplayListener(this, ui);
                ui.postDelayed(timeout, 8000);
                dialog.show();
            } catch (RuntimeException failed) {
                finish(this, "error:无法打开扫码界面，请重试");
            }
        }

        void dismiss() {
            ui.removeCallbacks(timeout);
            activity.getApplication().unregisterActivityLifecycleCallbacks(this);
            if (displays != null) displays.unregisterDisplayListener(this);
            if (dialog != null && dialog.isShowing()) {
                try { dialog.dismiss(); } catch (IllegalArgumentException detached) { /* Activity closed. */ }
            }
        }

        @Override public void onSurfaceTextureAvailable(SurfaceTexture surface, int w, int h) {
            if (current != this) return;
            int rotation = rotation();
            cameraThread.post(() -> open(surface, rotation));
        }

        private void open(SurfaceTexture surface, int rotation) {
            if (current != this) return;
            try {
                Camera.CameraInfo info = new Camera.CameraInfo();
                for (int id = 0; id < Camera.getNumberOfCameras(); id++) {
                    Camera.getCameraInfo(id, info);
                    if (info.facing == Camera.CameraInfo.CAMERA_FACING_BACK) {
                        camera = Camera.open(id);
                        sensor = info.orientation;
                        break;
                    }
                }
                if (camera == null) {
                    finish(this, "error:未找到后置相机");
                    return;
                }
                if (current != this) return;
                camera.setErrorCallback((error, source) -> finish(this, UNAVAILABLE));
                Camera.Parameters params = camera.getParameters();
                Camera.Size size = params.getPreviewSize();
                for (Camera.Size candidate : params.getSupportedPreviewSizes()) {
                    if (score(candidate) < score(size)) size = candidate;
                }
                params.setPreviewSize(size.width, size.height);
                params.setPreviewFormat(ImageFormat.NV21);
                List<String> modes = params.getSupportedFocusModes();
                if (modes.contains(Camera.Parameters.FOCUS_MODE_CONTINUOUS_PICTURE)) {
                    params.setFocusMode(Camera.Parameters.FOCUS_MODE_CONTINUOUS_PICTURE);
                } else if (modes.contains(Camera.Parameters.FOCUS_MODE_CONTINUOUS_VIDEO)) {
                    params.setFocusMode(Camera.Parameters.FOCUS_MODE_CONTINUOUS_VIDEO);
                } else if (modes.contains(Camera.Parameters.FOCUS_MODE_AUTO)) {
                    params.setFocusMode(Camera.Parameters.FOCUS_MODE_AUTO);
                }
                camera.setParameters(params);
                width = size.width;
                height = size.height;
                orient(rotation);
                if (current != this) return;
                camera.setPreviewTexture(surface);
                camera.setPreviewCallbackWithBuffer(this);
                camera.addCallbackBuffer(new byte[width * height * 3 / 2]);
                camera.startPreview();
                if (Camera.Parameters.FOCUS_MODE_AUTO.equals(params.getFocusMode())) focus();
            } catch (SecurityException denied) {
                finish(this, PERMISSION);
            } catch (IOException | RuntimeException failed) {
                finish(this, UNAVAILABLE);
            }
        }

        private static int score(Camera.Size size) {
            return Math.abs(size.width - 1280) + Math.abs(size.height - 720);
        }

        private void focus() {
            if (current != this || camera == null) return;
            try {
                camera.autoFocus((ok, source) -> {
                    if (current == this) cameraThread.postDelayed(this::focus, 1800);
                });
            } catch (RuntimeException ignored) { /* Fixed-focus drivers may reject triggers. */ }
        }

        private int rotation() {
            return activity.getWindowManager().getDefaultDisplay().getRotation() * 90;
        }

        private void orient(int rotation) {
            if (current != this || camera == null) return;
            int angle = (sensor - rotation + 360) % 360;
            try {
                if (angle != lastAngle) camera.setDisplayOrientation(angle);
                lastAngle = angle;
            } catch (RuntimeException failed) {
                finish(this, UNAVAILABLE);
                return;
            }
            float aspect = angle % 180 == 0 ? (float) width / height : (float) height / width;
            ui.post(() -> {
                if (current != this) return;
                Matrix crop = new Matrix();
                crop.setScale(Math.max(1, aspect), Math.max(1, 1 / aspect),
                        preview.getWidth() / 2f, preview.getHeight() / 2f);
                preview.setTransform(crop);
            });
        }

        @Override public void onPreviewFrame(byte[] data, Camera source) {
            if (current != this || source != camera) return;
            ui.removeCallbacks(timeout);
            String text = decode(data, width, height);
            if (!text.isEmpty()) {
                finish(this, "ok:" + text);
                return;
            }
            // Return one reusable buffer only when ready for another sample.
            // The live preview keeps running at the camera's native frame rate.
            ui.postDelayed(timeout, 5000);
            cameraThread.postDelayed(() -> {
                if (current != this) return;
                try { camera.addCallbackBuffer(data); }
                catch (RuntimeException failed) { finish(this, UNAVAILABLE); }
            }, 120);
        }

        void release() {
            ui.removeCallbacks(timeout);
            if (camera == null) return;
            try { camera.setPreviewCallbackWithBuffer(null); } catch (RuntimeException ignored) {}
            try { camera.stopPreview(); } catch (RuntimeException ignored) {}
            try { camera.release(); } catch (RuntimeException ignored) {}
            camera = null;
        }

        @Override public void onDisplayChanged(int id) {
            if (current != this) return;
            int rotation = rotation();
            cameraThread.post(() -> orient(rotation));
        }

        @Override public void onSurfaceTextureSizeChanged(SurfaceTexture surface, int w, int h) {
            onDisplayChanged(0);
        }

        @Override public boolean onSurfaceTextureDestroyed(SurfaceTexture surface) {
            finish(this, "cancel");
            return true;
        }

        @Override public void onActivityPaused(Activity owner) {
            if (owner == activity) finish(this, "cancel");
        }

        @Override public void onActivityDestroyed(Activity owner) { onActivityPaused(owner); }
        @Override public void onActivityStopped(Activity owner) { onActivityPaused(owner); }
        @Override public void onActivityCreated(Activity owner, Bundle state) {}
        @Override public void onActivityStarted(Activity owner) {}
        @Override public void onActivityResumed(Activity owner) {}
        @Override public void onActivitySaveInstanceState(Activity owner, Bundle state) {}
        @Override public void onDisplayAdded(int id) {}
        @Override public void onDisplayRemoved(int id) {}
        @Override public void onSurfaceTextureUpdated(SurfaceTexture surface) {}
    }
}
