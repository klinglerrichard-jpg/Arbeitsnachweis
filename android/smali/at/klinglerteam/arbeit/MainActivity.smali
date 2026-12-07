.class public Lat/klinglerteam/arbeit/MainActivity;
.super Landroid/app/Activity;

# Arbeitsnachweis: WebView mit der App aus assets/index.html
# (ausgeliefert unter https://appassets.androidplatform.net/, damit Speicher und Netz wie im Browser funktionieren)

.field public web:Landroid/webkit/WebView;
.field public pending:Landroid/webkit/ValueCallback;
.field public camUri:Landroid/net/Uri;

.method public constructor <init>()V
    .locals 0
    invoke-direct {p0}, Landroid/app/Activity;-><init>()V
    return-void
.end method

.method protected onCreate(Landroid/os/Bundle;)V
    .locals 4
    invoke-super {p0, p1}, Landroid/app/Activity;->onCreate(Landroid/os/Bundle;)V
    :try_start
    invoke-virtual {p0}, Landroid/app/Activity;->getWindow()Landroid/view/Window;
    move-result-object v0
    const v1, 0xff0d2c3e
    invoke-virtual {v0, v1}, Landroid/view/Window;->setStatusBarColor(I)V
    invoke-virtual {v0, v1}, Landroid/view/Window;->setNavigationBarColor(I)V
    :try_end
    .catch Ljava/lang/Throwable; {:try_start .. :try_end} :c1
    :c1
    new-instance v0, Landroid/webkit/WebView;
    invoke-direct {v0, p0}, Landroid/webkit/WebView;-><init>(Landroid/content/Context;)V
    iput-object v0, p0, Lat/klinglerteam/arbeit/MainActivity;->web:Landroid/webkit/WebView;
    invoke-virtual {v0}, Landroid/webkit/WebView;->getSettings()Landroid/webkit/WebSettings;
    move-result-object v1
    const/4 v2, 0x1
    invoke-virtual {v1, v2}, Landroid/webkit/WebSettings;->setJavaScriptEnabled(Z)V
    invoke-virtual {v1, v2}, Landroid/webkit/WebSettings;->setDomStorageEnabled(Z)V
    const/4 v2, 0x0
    invoke-virtual {v1, v2}, Landroid/webkit/WebSettings;->setAllowFileAccess(Z)V
    const/16 v2, 0x64
    invoke-virtual {v1, v2}, Landroid/webkit/WebSettings;->setTextZoom(I)V
    new-instance v1, Lat/klinglerteam/arbeit/Client;
    invoke-direct {v1, p0}, Lat/klinglerteam/arbeit/Client;-><init>(Lat/klinglerteam/arbeit/MainActivity;)V
    invoke-virtual {v0, v1}, Landroid/webkit/WebView;->setWebViewClient(Landroid/webkit/WebViewClient;)V
    new-instance v1, Lat/klinglerteam/arbeit/Chrome;
    invoke-direct {v1, p0}, Lat/klinglerteam/arbeit/Chrome;-><init>(Lat/klinglerteam/arbeit/MainActivity;)V
    invoke-virtual {v0, v1}, Landroid/webkit/WebView;->setWebChromeClient(Landroid/webkit/WebChromeClient;)V
    new-instance v1, Lat/klinglerteam/arbeit/Bridge;
    invoke-direct {v1, p0}, Lat/klinglerteam/arbeit/Bridge;-><init>(Lat/klinglerteam/arbeit/MainActivity;)V
    const-string v2, "AndroidApp"
    invoke-virtual {v0, v1, v2}, Landroid/webkit/WebView;->addJavascriptInterface(Ljava/lang/Object;Ljava/lang/String;)V
    invoke-virtual {p0, v0}, Landroid/app/Activity;->setContentView(Landroid/view/View;)V
    const-string v1, "https://appassets.androidplatform.net/index.html"
    invoke-virtual {v0, v1}, Landroid/webkit/WebView;->loadUrl(Ljava/lang/String;)V
    return-void
.end method

.method public onBackPressed()V
    .locals 1
    iget-object v0, p0, Lat/klinglerteam/arbeit/MainActivity;->web:Landroid/webkit/WebView;
    if-eqz v0, :sup
    invoke-virtual {v0}, Landroid/webkit/WebView;->canGoBack()Z
    move-result v0
    if-eqz v0, :sup
    iget-object v0, p0, Lat/klinglerteam/arbeit/MainActivity;->web:Landroid/webkit/WebView;
    invoke-virtual {v0}, Landroid/webkit/WebView;->goBack()V
    return-void
    :sup
    invoke-super {p0}, Landroid/app/Activity;->onBackPressed()V
    return-void
.end method

# startet eine Activity auf dem UI-Thread (Intent) bzw. druckt (null)
.method public go(Landroid/content/Intent;)V
    .locals 1
    new-instance v0, Lat/klinglerteam/arbeit/Job;
    invoke-direct {v0, p0, p1}, Lat/klinglerteam/arbeit/Job;-><init>(Lat/klinglerteam/arbeit/MainActivity;Landroid/content/Intent;)V
    invoke-virtual {p0, v0}, Landroid/app/Activity;->runOnUiThread(Ljava/lang/Runnable;)V
    return-void
.end method

.method protected onActivityResult(IILandroid/content/Intent;)V
    .locals 6
    invoke-super {p0, p1, p2, p3}, Landroid/app/Activity;->onActivityResult(IILandroid/content/Intent;)V
    iget-object v0, p0, Lat/klinglerteam/arbeit/MainActivity;->pending:Landroid/webkit/ValueCallback;
    if-nez v0, :have
    return-void
    :have
    const/4 v1, 0x0
    const/4 v2, -0x1
    const/16 v3, 0x2a
    if-ne p1, v3, :pick
    # Kamera
    iget-object v3, p0, Lat/klinglerteam/arbeit/MainActivity;->camUri:Landroid/net/Uri;
    if-eqz v3, :done
    if-ne p2, v2, :camdel
    const/4 v4, 0x1
    new-array v1, v4, [Landroid/net/Uri;
    const/4 v4, 0x0
    aput-object v3, v1, v4
    goto :camclr
    :camdel
    :try_s1
    invoke-virtual {p0}, Landroid/app/Activity;->getContentResolver()Landroid/content/ContentResolver;
    move-result-object v4
    const/4 v5, 0x0
    invoke-virtual {v4, v3, v5, v5}, Landroid/content/ContentResolver;->delete(Landroid/net/Uri;Ljava/lang/String;[Ljava/lang/String;)I
    :try_e1
    .catch Ljava/lang/Throwable; {:try_s1 .. :try_e1} :camclr
    :camclr
    const/4 v3, 0x0
    iput-object v3, p0, Lat/klinglerteam/arbeit/MainActivity;->camUri:Landroid/net/Uri;
    goto :done
    :pick
    if-ne p2, v2, :done
    if-eqz p3, :done
    invoke-virtual {p3}, Landroid/content/Intent;->getClipData()Landroid/content/ClipData;
    move-result-object v3
    if-eqz v3, :single
    invoke-virtual {v3}, Landroid/content/ClipData;->getItemCount()I
    move-result v4
    if-lez v4, :single
    new-array v1, v4, [Landroid/net/Uri;
    const/4 v5, 0x0
    :loop
    if-ge v5, v4, :done
    invoke-virtual {v3, v5}, Landroid/content/ClipData;->getItemAt(I)Landroid/content/ClipData$Item;
    move-result-object v2
    invoke-virtual {v2}, Landroid/content/ClipData$Item;->getUri()Landroid/net/Uri;
    move-result-object v2
    aput-object v2, v1, v5
    add-int/lit8 v5, v5, 0x1
    goto :loop
    :single
    invoke-virtual {p3}, Landroid/content/Intent;->getData()Landroid/net/Uri;
    move-result-object v3
    if-eqz v3, :done
    const/4 v4, 0x1
    new-array v1, v4, [Landroid/net/Uri;
    const/4 v4, 0x0
    aput-object v3, v1, v4
    :done
    invoke-interface {v0, v1}, Landroid/webkit/ValueCallback;->onReceiveValue(Ljava/lang/Object;)V
    const/4 v0, 0x0
    iput-object v0, p0, Lat/klinglerteam/arbeit/MainActivity;->pending:Landroid/webkit/ValueCallback;
    return-void
.end method

# PDF (Base64) im Ordner Download speichern, gibt die content://-Uri zurück
.method public savePdf(Ljava/lang/String;Ljava/lang/String;)Landroid/net/Uri;
    .locals 5
    .annotation system Ldalvik/annotation/Throws;
        value = {
            Ljava/lang/Exception;
        }
    .end annotation
    const/4 v0, 0x0
    invoke-static {p1, v0}, Landroid/util/Base64;->decode(Ljava/lang/String;I)[B
    move-result-object v0
    new-instance v1, Landroid/content/ContentValues;
    invoke-direct {v1}, Landroid/content/ContentValues;-><init>()V
    const-string v2, "_display_name"
    invoke-virtual {v1, v2, p2}, Landroid/content/ContentValues;->put(Ljava/lang/String;Ljava/lang/String;)V
    const-string v2, "mime_type"
    const-string v3, "application/pdf"
    invoke-virtual {v1, v2, v3}, Landroid/content/ContentValues;->put(Ljava/lang/String;Ljava/lang/String;)V
    const-string v2, "relative_path"
    const-string v3, "Download"
    invoke-virtual {v1, v2, v3}, Landroid/content/ContentValues;->put(Ljava/lang/String;Ljava/lang/String;)V
    invoke-virtual {p0}, Landroid/app/Activity;->getContentResolver()Landroid/content/ContentResolver;
    move-result-object v2
    sget-object v3, Landroid/provider/MediaStore$Downloads;->EXTERNAL_CONTENT_URI:Landroid/net/Uri;
    invoke-virtual {v2, v3, v1}, Landroid/content/ContentResolver;->insert(Landroid/net/Uri;Landroid/content/ContentValues;)Landroid/net/Uri;
    move-result-object v3
    if-nez v3, :ok
    new-instance v0, Ljava/lang/Exception;
    const-string v1, "Speichern im Ordner Download nicht möglich"
    invoke-direct {v0, v1}, Ljava/lang/Exception;-><init>(Ljava/lang/String;)V
    throw v0
    :ok
    invoke-virtual {v2, v3}, Landroid/content/ContentResolver;->openOutputStream(Landroid/net/Uri;)Ljava/io/OutputStream;
    move-result-object v4
    invoke-virtual {v4, v0}, Ljava/io/OutputStream;->write([B)V
    invoke-virtual {v4}, Ljava/io/OutputStream;->close()V
    return-object v3
.end method
