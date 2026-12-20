package at.klinglerteam.arbeit;

import android.app.Activity;
import android.content.ClipData;
import android.content.ContentValues;
import android.content.Intent;
import android.graphics.Color;
import android.net.Uri;
import android.os.Build;
import android.os.Bundle;
import android.print.PrintManager;
import android.provider.MediaStore;
import android.util.Base64;
import android.view.View;
import android.view.WindowInsets;
import android.view.WindowInsetsController;
import android.webkit.JavascriptInterface;
import android.webkit.ValueCallback;
import android.webkit.WebChromeClient;
import android.webkit.WebResourceRequest;
import android.webkit.WebResourceResponse;
import android.webkit.WebSettings;
import android.webkit.WebView;
import android.webkit.WebViewClient;
import android.widget.FrameLayout;
import android.window.OnBackInvokedDispatcher;

import java.io.InputStream;
import java.io.OutputStream;

/**
 * Arbeitsnachweis – Play-Store-Version.
 * Zeigt die App aus assets/index.html in einer WebView an (Adresse https://appassets.androidplatform.net/index.html,
 * damit Speicher und Anmeldung wie bei der bisherigen App funktionieren) und stellt der Seite die Brücke
 * "AndroidApp" bereit: PDF speichern/teilen/mailen, Links öffnen, drucken.
 */
public class MainActivity extends Activity {

    static final String HOST = "appassets.androidplatform.net";
    static final int REQ_PICK = 41, REQ_CAM = 42;
    static final int NAVY = Color.rgb(13, 44, 62);

    WebView web;
    ValueCallback<Uri[]> pending;
    Uri camUri;

    @Override
    protected void onCreate(Bundle saved) {
        super.onCreate(saved);

        FrameLayout root = new FrameLayout(this);
        root.setBackgroundColor(NAVY);
        web = new WebView(this);
        root.addView(web, new FrameLayout.LayoutParams(FrameLayout.LayoutParams.MATCH_PARENT, FrameLayout.LayoutParams.MATCH_PARENT));
        setContentView(root);

        // Android 15/16 zeichnet randlos: Platz für Statusleiste, Navigationsleiste und Tastatur freihalten
        root.setOnApplyWindowInsetsListener((v, insets) -> {
            int l, t, r, b;
            if (Build.VERSION.SDK_INT >= 30) {
                android.graphics.Insets i = insets.getInsets(WindowInsets.Type.systemBars() | WindowInsets.Type.displayCutout() | WindowInsets.Type.ime());
                l = i.left; t = i.top; r = i.right; b = i.bottom;
            } else {
                l = insets.getSystemWindowInsetLeft(); t = insets.getSystemWindowInsetTop();
                r = insets.getSystemWindowInsetRight(); b = insets.getSystemWindowInsetBottom();
            }
            v.setPadding(l, t, r, b);
            return insets;
        });
        if (Build.VERSION.SDK_INT >= 30) {
            WindowInsetsController c = getWindow().getInsetsController();
            if (c != null) c.setSystemBarsAppearance(0, WindowInsetsController.APPEARANCE_LIGHT_STATUS_BARS | WindowInsetsController.APPEARANCE_LIGHT_NAVIGATION_BARS);
        } else {
            getWindow().setStatusBarColor(NAVY);
            getWindow().setNavigationBarColor(NAVY);
        }

        WebSettings s = web.getSettings();
        s.setJavaScriptEnabled(true);
        s.setDomStorageEnabled(true);
        s.setAllowFileAccess(false);
        s.setTextZoom(100);
        web.setWebViewClient(new Client());
        web.setWebChromeClient(new Chrome());
        web.addJavascriptInterface(new Bridge(), "AndroidApp");

        // Zurück-Taste / Zurück-Geste (ab Android 13 über OnBackInvokedDispatcher, onBackPressed wird ab Android 16 nicht mehr aufgerufen)
        if (Build.VERSION.SDK_INT >= 33) {
            getOnBackInvokedDispatcher().registerOnBackInvokedCallback(OnBackInvokedDispatcher.PRIORITY_DEFAULT, this::zurueck);
        }

        if (saved != null) web.restoreState(saved);
        else web.loadUrl("https://" + HOST + "/index.html");
    }

    void zurueck() {
        if (web != null && web.canGoBack()) web.goBack();
        else finish();
    }

    @SuppressWarnings("deprecation")
    @Override
    public void onBackPressed() { zurueck(); }

    @Override
    protected void onSaveInstanceState(Bundle out) {
        super.onSaveInstanceState(out);
        if (web != null) web.saveState(out);
    }

    void go(Intent i) {
        runOnUiThread(() -> {
            try { startActivity(i); } catch (Exception e) { /* keine passende App */ }
        });
    }

    Uri savePdf(String b64, String name) throws Exception {
        byte[] data = Base64.decode(b64, Base64.DEFAULT);
        ContentValues v = new ContentValues();
        v.put(MediaStore.MediaColumns.DISPLAY_NAME, name);
        v.put(MediaStore.MediaColumns.MIME_TYPE, "application/pdf");
        v.put(MediaStore.MediaColumns.RELATIVE_PATH, "Download");
        Uri u = getContentResolver().insert(MediaStore.Downloads.EXTERNAL_CONTENT_URI, v);
        if (u == null) throw new Exception("Speichern im Ordner Download nicht möglich");
        try (OutputStream o = getContentResolver().openOutputStream(u)) {
            if (o == null) throw new Exception("Speichern im Ordner Download nicht möglich");
            o.write(data);
        }
        return u;
    }

    @Override
    protected void onActivityResult(int req, int res, Intent data) {
        super.onActivityResult(req, res, data);
        if (pending == null) return;
        Uri[] out = null;
        if (req == REQ_CAM) {
            if (res == RESULT_OK && camUri != null) out = new Uri[]{camUri};
            else if (camUri != null) { try { getContentResolver().delete(camUri, null, null); } catch (Exception e) { /* egal */ } }
            camUri = null;
        } else if (req == REQ_PICK && res == RESULT_OK && data != null) {
            ClipData cd = data.getClipData();
            if (cd != null && cd.getItemCount() > 0) {
                out = new Uri[cd.getItemCount()];
                for (int i = 0; i < cd.getItemCount(); i++) out[i] = cd.getItemAt(i).getUri();
            } else if (data.getData() != null) {
                out = new Uri[]{data.getData()};
            }
        }
        pending.onReceiveValue(out);
        pending = null;
    }

    /** Liefert die App-Dateien aus assets/ unter https://appassets.androidplatform.net/ aus. */
    class Client extends WebViewClient {
        @Override
        public boolean shouldOverrideUrlLoading(WebView v, WebResourceRequest r) {
            Uri u = r.getUrl();
            if (HOST.equals(u.getHost())) return false;
            go(new Intent(Intent.ACTION_VIEW, u));
            return true;
        }

        @Override
        public WebResourceResponse shouldInterceptRequest(WebView v, WebResourceRequest r) {
            Uri u = r.getUrl();
            if (!HOST.equals(u.getHost())) return null;
            String p = u.getPath();
            if (p == null || p.length() < 2) p = "/index.html";
            p = p.substring(1);
            String mime = "application/octet-stream";
            if (p.endsWith(".html")) mime = "text/html";
            else if (p.endsWith(".js")) mime = "application/javascript";
            else if (p.endsWith(".css")) mime = "text/css";
            else if (p.endsWith(".png")) mime = "image/png";
            else if (p.endsWith(".jpg") || p.endsWith(".jpeg")) mime = "image/jpeg";
            try {
                InputStream in = getAssets().open(p);
                return new WebResourceResponse(mime, "UTF-8", in);
            } catch (Exception e) {
                return new WebResourceResponse("text/plain", "UTF-8", 404, "Not Found", null, null);
            }
        }
    }

    /** Foto aufnehmen (Kamera) oder aus der Galerie wählen. */
    class Chrome extends WebChromeClient {
        @Override
        public boolean onShowFileChooser(WebView v, ValueCallback<Uri[]> cb, FileChooserParams params) {
            if (pending != null) pending.onReceiveValue(null);
            pending = cb;
            try {
                if (params.isCaptureEnabled()) {
                    ContentValues cv = new ContentValues();
                    cv.put(MediaStore.MediaColumns.DISPLAY_NAME, "Arbeitsnachweis_" + System.currentTimeMillis() + ".jpg");
                    cv.put(MediaStore.MediaColumns.MIME_TYPE, "image/jpeg");
                    cv.put(MediaStore.MediaColumns.RELATIVE_PATH, "Pictures/Arbeitsnachweis");
                    camUri = getContentResolver().insert(MediaStore.Images.Media.EXTERNAL_CONTENT_URI, cv);
                    Intent i = new Intent(MediaStore.ACTION_IMAGE_CAPTURE);
                    i.putExtra(MediaStore.EXTRA_OUTPUT, camUri);
                    i.setClipData(ClipData.newRawUri("foto", camUri));
                    i.addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION | Intent.FLAG_GRANT_WRITE_URI_PERMISSION);
                    startActivityForResult(i, REQ_CAM);
                } else {
                    Intent i = new Intent(Intent.ACTION_GET_CONTENT);
                    i.addCategory(Intent.CATEGORY_OPENABLE);
                    i.setType("image/*");
                    if (params.getMode() == FileChooserParams.MODE_OPEN_MULTIPLE) i.putExtra(Intent.EXTRA_ALLOW_MULTIPLE, true);
                    startActivityForResult(Intent.createChooser(i, "Fotos auswählen"), REQ_PICK);
                }
                return true;
            } catch (Exception e) {
                pending = null;
                cb.onReceiveValue(null);
                return false;
            }
        }
    }

    /** Brücke für die Seite: window.AndroidApp.* */
    class Bridge {
        @JavascriptInterface
        public String handlePdf(String b64, String name, String mode) {
            try {
                Uri u = savePdf(b64, name);
                if ("share".equals(mode)) {
                    Intent i = new Intent(Intent.ACTION_SEND);
                    i.setType("application/pdf");
                    i.putExtra(Intent.EXTRA_STREAM, u);
                    i.putExtra(Intent.EXTRA_SUBJECT, name);
                    i.setClipData(ClipData.newRawUri(name, u));
                    i.addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION);
                    Intent c = Intent.createChooser(i, "Arbeitsnachweis teilen");
                    c.addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION);
                    go(c);
                } else if ("view".equals(mode)) {
                    Intent i = new Intent(Intent.ACTION_VIEW);
                    i.setDataAndType(u, "application/pdf");
                    i.addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION);
                    go(i);
                }
                return "ok";
            } catch (Throwable t) {
                return t.toString();
            }
        }

        @JavascriptInterface
        public String mailPdf(String b64, String name, String to, String subject, String text) {
            try {
                Uri u = savePdf(b64, name);
                Intent i = new Intent(Intent.ACTION_SEND);
                i.setType("application/pdf");
                i.putExtra(Intent.EXTRA_EMAIL, new String[]{to});
                i.putExtra(Intent.EXTRA_SUBJECT, subject);
                i.putExtra(Intent.EXTRA_TEXT, text);
                i.putExtra(Intent.EXTRA_STREAM, u);
                i.setClipData(ClipData.newRawUri(name, u));
                i.addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION);
                i.setSelector(new Intent(Intent.ACTION_SENDTO, Uri.parse("mailto:")));
                go(i);
                return "ok";
            } catch (Throwable t) {
                return t.toString();
            }
        }

        @JavascriptInterface
        public void openUrl(String url) {
            go(new Intent(Intent.ACTION_VIEW, Uri.parse(url)));
        }

        @JavascriptInterface
        public void print() {
            runOnUiThread(() -> {
                PrintManager pm = (PrintManager) getSystemService(PRINT_SERVICE);
                if (pm != null) pm.print("Arbeitsnachweis", web.createPrintDocumentAdapter("Arbeitsnachweis"), null);
            });
        }
    }
}
