.class public Lat/klinglerteam/arbeit/Chrome;
.super Landroid/webkit/WebChromeClient;

.field public act:Lat/klinglerteam/arbeit/MainActivity;

.method public constructor <init>(Lat/klinglerteam/arbeit/MainActivity;)V
    .locals 0
    invoke-direct {p0}, Landroid/webkit/WebChromeClient;-><init>()V
    iput-object p1, p0, Lat/klinglerteam/arbeit/Chrome;->act:Lat/klinglerteam/arbeit/MainActivity;
    return-void
.end method

# Foto aufnehmen (Kamera) oder aus der Galerie wählen
.method public onShowFileChooser(Landroid/webkit/WebView;Landroid/webkit/ValueCallback;Landroid/webkit/WebChromeClient$FileChooserParams;)Z
    .locals 7
    iget-object v0, p0, Lat/klinglerteam/arbeit/Chrome;->act:Lat/klinglerteam/arbeit/MainActivity;
    iget-object v1, v0, Lat/klinglerteam/arbeit/MainActivity;->pending:Landroid/webkit/ValueCallback;
    if-eqz v1, :nop
    const/4 v2, 0x0
    invoke-interface {v1, v2}, Landroid/webkit/ValueCallback;->onReceiveValue(Ljava/lang/Object;)V
    :nop
    iput-object p2, v0, Lat/klinglerteam/arbeit/MainActivity;->pending:Landroid/webkit/ValueCallback;
    :try_s
    invoke-virtual {p3}, Landroid/webkit/WebChromeClient$FileChooserParams;->isCaptureEnabled()Z
    move-result v1
    if-eqz v1, :gallery
    new-instance v1, Landroid/content/ContentValues;
    invoke-direct {v1}, Landroid/content/ContentValues;-><init>()V
    new-instance v2, Ljava/lang/StringBuilder;
    const-string v3, "Arbeitsnachweis_"
    invoke-direct {v2, v3}, Ljava/lang/StringBuilder;-><init>(Ljava/lang/String;)V
    invoke-static {}, Ljava/lang/System;->currentTimeMillis()J
    move-result-wide v3
    invoke-virtual {v2, v3, v4}, Ljava/lang/StringBuilder;->append(J)Ljava/lang/StringBuilder;
    const-string v3, ".jpg"
    invoke-virtual {v2, v3}, Ljava/lang/StringBuilder;->append(Ljava/lang/String;)Ljava/lang/StringBuilder;
    invoke-virtual {v2}, Ljava/lang/StringBuilder;->toString()Ljava/lang/String;
    move-result-object v2
    const-string v3, "_display_name"
    invoke-virtual {v1, v3, v2}, Landroid/content/ContentValues;->put(Ljava/lang/String;Ljava/lang/String;)V
    const-string v3, "mime_type"
    const-string v2, "image/jpeg"
    invoke-virtual {v1, v3, v2}, Landroid/content/ContentValues;->put(Ljava/lang/String;Ljava/lang/String;)V
    const-string v3, "relative_path"
    const-string v2, "Pictures/Arbeitsnachweis"
    invoke-virtual {v1, v3, v2}, Landroid/content/ContentValues;->put(Ljava/lang/String;Ljava/lang/String;)V
    invoke-virtual {v0}, Landroid/app/Activity;->getContentResolver()Landroid/content/ContentResolver;
    move-result-object v2
    sget-object v3, Landroid/provider/MediaStore$Images$Media;->EXTERNAL_CONTENT_URI:Landroid/net/Uri;
    invoke-virtual {v2, v3, v1}, Landroid/content/ContentResolver;->insert(Landroid/net/Uri;Landroid/content/ContentValues;)Landroid/net/Uri;
    move-result-object v2
    iput-object v2, v0, Lat/klinglerteam/arbeit/MainActivity;->camUri:Landroid/net/Uri;
    new-instance v1, Landroid/content/Intent;
    const-string v3, "android.media.action.IMAGE_CAPTURE"
    invoke-direct {v1, v3}, Landroid/content/Intent;-><init>(Ljava/lang/String;)V
    const-string v3, "output"
    invoke-virtual {v1, v3, v2}, Landroid/content/Intent;->putExtra(Ljava/lang/String;Landroid/os/Parcelable;)Landroid/content/Intent;
    const-string v3, "foto"
    invoke-static {v3, v2}, Landroid/content/ClipData;->newRawUri(Ljava/lang/CharSequence;Landroid/net/Uri;)Landroid/content/ClipData;
    move-result-object v3
    invoke-virtual {v1, v3}, Landroid/content/Intent;->setClipData(Landroid/content/ClipData;)V
    const/4 v3, 0x3
    invoke-virtual {v1, v3}, Landroid/content/Intent;->addFlags(I)Landroid/content/Intent;
    const/16 v3, 0x2a
    invoke-virtual {v0, v1, v3}, Landroid/app/Activity;->startActivityForResult(Landroid/content/Intent;I)V
    goto :ok
    :gallery
    new-instance v1, Landroid/content/Intent;
    const-string v3, "android.intent.action.GET_CONTENT"
    invoke-direct {v1, v3}, Landroid/content/Intent;-><init>(Ljava/lang/String;)V
    const-string v3, "android.intent.category.OPENABLE"
    invoke-virtual {v1, v3}, Landroid/content/Intent;->addCategory(Ljava/lang/String;)Landroid/content/Intent;
    const-string v3, "image/*"
    invoke-virtual {v1, v3}, Landroid/content/Intent;->setType(Ljava/lang/String;)Landroid/content/Intent;
    invoke-virtual {p3}, Landroid/webkit/WebChromeClient$FileChooserParams;->getMode()I
    move-result v3
    const/4 v4, 0x1
    if-ne v3, v4, :one
    const-string v3, "android.intent.extra.ALLOW_MULTIPLE"
    invoke-virtual {v1, v3, v4}, Landroid/content/Intent;->putExtra(Ljava/lang/String;Z)Landroid/content/Intent;
    :one
    const-string v3, "Fotos auswählen"
    invoke-static {v1, v3}, Landroid/content/Intent;->createChooser(Landroid/content/Intent;Ljava/lang/CharSequence;)Landroid/content/Intent;
    move-result-object v1
    const/16 v3, 0x29
    invoke-virtual {v0, v1, v3}, Landroid/app/Activity;->startActivityForResult(Landroid/content/Intent;I)V
    :ok
    :try_e
    .catch Ljava/lang/Throwable; {:try_s .. :try_e} :err
    const/4 v1, 0x1
    return v1
    :err
    const/4 v1, 0x0
    iput-object v1, v0, Lat/klinglerteam/arbeit/MainActivity;->pending:Landroid/webkit/ValueCallback;
    return v1
.end method
