.class public Lat/klinglerteam/arbeit/Client;
.super Landroid/webkit/WebViewClient;

.field public act:Lat/klinglerteam/arbeit/MainActivity;

.method public constructor <init>(Lat/klinglerteam/arbeit/MainActivity;)V
    .locals 0
    invoke-direct {p0}, Landroid/webkit/WebViewClient;-><init>()V
    iput-object p1, p0, Lat/klinglerteam/arbeit/Client;->act:Lat/klinglerteam/arbeit/MainActivity;
    return-void
.end method

# Eigene Seiten in der App, alles andere (Links, mailto:) extern öffnen
.method public shouldOverrideUrlLoading(Landroid/webkit/WebView;Landroid/webkit/WebResourceRequest;)Z
    .locals 3
    invoke-interface {p2}, Landroid/webkit/WebResourceRequest;->getUrl()Landroid/net/Uri;
    move-result-object v0
    if-eqz v0, :ext
    invoke-virtual {v0}, Landroid/net/Uri;->getHost()Ljava/lang/String;
    move-result-object v1
    const-string v2, "appassets.androidplatform.net"
    invoke-virtual {v2, v1}, Ljava/lang/String;->equals(Ljava/lang/Object;)Z
    move-result v1
    if-eqz v1, :ext
    const/4 v1, 0x0
    return v1
    :ext
    new-instance v1, Landroid/content/Intent;
    const-string v2, "android.intent.action.VIEW"
    invoke-direct {v1, v2, v0}, Landroid/content/Intent;-><init>(Ljava/lang/String;Landroid/net/Uri;)V
    iget-object v2, p0, Lat/klinglerteam/arbeit/Client;->act:Lat/klinglerteam/arbeit/MainActivity;
    invoke-virtual {v2, v1}, Lat/klinglerteam/arbeit/MainActivity;->go(Landroid/content/Intent;)V
    const/4 v1, 0x1
    return v1
.end method

# Dateien unter https://appassets.androidplatform.net/ aus assets/ liefern
.method public shouldInterceptRequest(Landroid/webkit/WebView;Landroid/webkit/WebResourceRequest;)Landroid/webkit/WebResourceResponse;
    .locals 6
    const/4 v5, 0x0
    invoke-interface {p2}, Landroid/webkit/WebResourceRequest;->getUrl()Landroid/net/Uri;
    move-result-object v0
    if-nez v0, :h
    return-object v5
    :h
    invoke-virtual {v0}, Landroid/net/Uri;->getHost()Ljava/lang/String;
    move-result-object v1
    const-string v2, "appassets.androidplatform.net"
    invoke-virtual {v2, v1}, Ljava/lang/String;->equals(Ljava/lang/Object;)Z
    move-result v1
    if-nez v1, :mine
    return-object v5
    :mine
    invoke-virtual {v0}, Landroid/net/Uri;->getPath()Ljava/lang/String;
    move-result-object v1
    if-eqz v1, :idx
    invoke-virtual {v1}, Ljava/lang/String;->length()I
    move-result v2
    const/4 v3, 0x2
    if-ge v2, v3, :strip
    :idx
    const-string v1, "/index.html"
    :strip
    const/4 v2, 0x1
    invoke-virtual {v1, v2}, Ljava/lang/String;->substring(I)Ljava/lang/String;
    move-result-object v1
    const-string v2, "application/octet-stream"
    const-string v3, ".html"
    invoke-virtual {v1, v3}, Ljava/lang/String;->endsWith(Ljava/lang/String;)Z
    move-result v3
    if-eqz v3, :m2
    const-string v2, "text/html"
    goto :mok
    :m2
    const-string v3, ".js"
    invoke-virtual {v1, v3}, Ljava/lang/String;->endsWith(Ljava/lang/String;)Z
    move-result v3
    if-eqz v3, :m3
    const-string v2, "application/javascript"
    goto :mok
    :m3
    const-string v3, ".png"
    invoke-virtual {v1, v3}, Ljava/lang/String;->endsWith(Ljava/lang/String;)Z
    move-result v3
    if-eqz v3, :mok
    const-string v2, "image/png"
    :mok
    :try_s
    iget-object v3, p0, Lat/klinglerteam/arbeit/Client;->act:Lat/klinglerteam/arbeit/MainActivity;
    invoke-virtual {v3}, Landroid/app/Activity;->getAssets()Landroid/content/res/AssetManager;
    move-result-object v3
    invoke-virtual {v3, v1}, Landroid/content/res/AssetManager;->open(Ljava/lang/String;)Ljava/io/InputStream;
    move-result-object v3
    new-instance v4, Landroid/webkit/WebResourceResponse;
    const-string v0, "UTF-8"
    invoke-direct {v4, v2, v0, v3}, Landroid/webkit/WebResourceResponse;-><init>(Ljava/lang/String;Ljava/lang/String;Ljava/io/InputStream;)V
    :try_e
    .catch Ljava/lang/Throwable; {:try_s .. :try_e} :err
    return-object v4
    :err
    return-object v5
.end method
