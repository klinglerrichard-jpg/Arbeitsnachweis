.class public Lat/klinglerteam/arbeit/Bridge;
.super Ljava/lang/Object;

# JavaScript-Schnittstelle "AndroidApp": PDF speichern/teilen/ansehen, Mail mit Anhang, Links, Drucken

.field public act:Lat/klinglerteam/arbeit/MainActivity;

.method public constructor <init>(Lat/klinglerteam/arbeit/MainActivity;)V
    .locals 0
    invoke-direct {p0}, Ljava/lang/Object;-><init>()V
    iput-object p1, p0, Lat/klinglerteam/arbeit/Bridge;->act:Lat/klinglerteam/arbeit/MainActivity;
    return-void
.end method

.method public handlePdf(Ljava/lang/String;Ljava/lang/String;Ljava/lang/String;)Ljava/lang/String;
    .locals 5
    .annotation runtime Landroid/webkit/JavascriptInterface;
    .end annotation
    iget-object v0, p0, Lat/klinglerteam/arbeit/Bridge;->act:Lat/klinglerteam/arbeit/MainActivity;
    :try_s
    invoke-virtual {v0, p1, p2}, Lat/klinglerteam/arbeit/MainActivity;->savePdf(Ljava/lang/String;Ljava/lang/String;)Landroid/net/Uri;
    move-result-object v1
    const-string v2, "share"
    invoke-virtual {v2, p3}, Ljava/lang/String;->equals(Ljava/lang/Object;)Z
    move-result v2
    if-eqz v2, :view
    new-instance v2, Landroid/content/Intent;
    const-string v3, "android.intent.action.SEND"
    invoke-direct {v2, v3}, Landroid/content/Intent;-><init>(Ljava/lang/String;)V
    const-string v3, "application/pdf"
    invoke-virtual {v2, v3}, Landroid/content/Intent;->setType(Ljava/lang/String;)Landroid/content/Intent;
    const-string v3, "android.intent.extra.STREAM"
    invoke-virtual {v2, v3, v1}, Landroid/content/Intent;->putExtra(Ljava/lang/String;Landroid/os/Parcelable;)Landroid/content/Intent;
    const-string v3, "android.intent.extra.SUBJECT"
    invoke-virtual {v2, v3, p2}, Landroid/content/Intent;->putExtra(Ljava/lang/String;Ljava/lang/String;)Landroid/content/Intent;
    invoke-static {p2, v1}, Landroid/content/ClipData;->newRawUri(Ljava/lang/CharSequence;Landroid/net/Uri;)Landroid/content/ClipData;
    move-result-object v3
    invoke-virtual {v2, v3}, Landroid/content/Intent;->setClipData(Landroid/content/ClipData;)V
    const/4 v4, 0x1
    invoke-virtual {v2, v4}, Landroid/content/Intent;->addFlags(I)Landroid/content/Intent;
    const-string v3, "Arbeitsnachweis teilen"
    invoke-static {v2, v3}, Landroid/content/Intent;->createChooser(Landroid/content/Intent;Ljava/lang/CharSequence;)Landroid/content/Intent;
    move-result-object v2
    invoke-virtual {v2, v4}, Landroid/content/Intent;->addFlags(I)Landroid/content/Intent;
    invoke-virtual {v0, v2}, Lat/klinglerteam/arbeit/MainActivity;->go(Landroid/content/Intent;)V
    goto :ok
    :view
    const-string v2, "view"
    invoke-virtual {v2, p3}, Ljava/lang/String;->equals(Ljava/lang/Object;)Z
    move-result v2
    if-eqz v2, :ok
    new-instance v2, Landroid/content/Intent;
    const-string v3, "android.intent.action.VIEW"
    invoke-direct {v2, v3}, Landroid/content/Intent;-><init>(Ljava/lang/String;)V
    const-string v3, "application/pdf"
    invoke-virtual {v2, v1, v3}, Landroid/content/Intent;->setDataAndType(Landroid/net/Uri;Ljava/lang/String;)Landroid/content/Intent;
    const/4 v4, 0x1
    invoke-virtual {v2, v4}, Landroid/content/Intent;->addFlags(I)Landroid/content/Intent;
    invoke-virtual {v0, v2}, Lat/klinglerteam/arbeit/MainActivity;->go(Landroid/content/Intent;)V
    :ok
    :try_e
    .catch Ljava/lang/Throwable; {:try_s .. :try_e} :err
    const-string v0, "ok"
    return-object v0
    :err
    move-exception v0
    invoke-virtual {v0}, Ljava/lang/Throwable;->toString()Ljava/lang/String;
    move-result-object v0
    return-object v0
.end method

.method public mailPdf(Ljava/lang/String;Ljava/lang/String;Ljava/lang/String;Ljava/lang/String;Ljava/lang/String;)Ljava/lang/String;
    .locals 5
    .annotation runtime Landroid/webkit/JavascriptInterface;
    .end annotation
    iget-object v0, p0, Lat/klinglerteam/arbeit/Bridge;->act:Lat/klinglerteam/arbeit/MainActivity;
    :try_s
    invoke-virtual {v0, p1, p2}, Lat/klinglerteam/arbeit/MainActivity;->savePdf(Ljava/lang/String;Ljava/lang/String;)Landroid/net/Uri;
    move-result-object v1
    new-instance v2, Landroid/content/Intent;
    const-string v3, "android.intent.action.SEND"
    invoke-direct {v2, v3}, Landroid/content/Intent;-><init>(Ljava/lang/String;)V
    const-string v3, "application/pdf"
    invoke-virtual {v2, v3}, Landroid/content/Intent;->setType(Ljava/lang/String;)Landroid/content/Intent;
    const/4 v3, 0x1
    new-array v3, v3, [Ljava/lang/String;
    const/4 v4, 0x0
    aput-object p3, v3, v4
    const-string v4, "android.intent.extra.EMAIL"
    invoke-virtual {v2, v4, v3}, Landroid/content/Intent;->putExtra(Ljava/lang/String;[Ljava/lang/String;)Landroid/content/Intent;
    const-string v4, "android.intent.extra.SUBJECT"
    invoke-virtual {v2, v4, p4}, Landroid/content/Intent;->putExtra(Ljava/lang/String;Ljava/lang/String;)Landroid/content/Intent;
    const-string v4, "android.intent.extra.TEXT"
    invoke-virtual {v2, v4, p5}, Landroid/content/Intent;->putExtra(Ljava/lang/String;Ljava/lang/String;)Landroid/content/Intent;
    const-string v4, "android.intent.extra.STREAM"
    invoke-virtual {v2, v4, v1}, Landroid/content/Intent;->putExtra(Ljava/lang/String;Landroid/os/Parcelable;)Landroid/content/Intent;
    invoke-static {p2, v1}, Landroid/content/ClipData;->newRawUri(Ljava/lang/CharSequence;Landroid/net/Uri;)Landroid/content/ClipData;
    move-result-object v3
    invoke-virtual {v2, v3}, Landroid/content/Intent;->setClipData(Landroid/content/ClipData;)V
    const/4 v3, 0x1
    invoke-virtual {v2, v3}, Landroid/content/Intent;->addFlags(I)Landroid/content/Intent;
    new-instance v3, Landroid/content/Intent;
    const-string v4, "mailto:"
    invoke-static {v4}, Landroid/net/Uri;->parse(Ljava/lang/String;)Landroid/net/Uri;
    move-result-object v4
    const-string v1, "android.intent.action.SENDTO"
    invoke-direct {v3, v1, v4}, Landroid/content/Intent;-><init>(Ljava/lang/String;Landroid/net/Uri;)V
    invoke-virtual {v2, v3}, Landroid/content/Intent;->setSelector(Landroid/content/Intent;)V
    invoke-virtual {v0, v2}, Lat/klinglerteam/arbeit/MainActivity;->go(Landroid/content/Intent;)V
    :try_e
    .catch Ljava/lang/Throwable; {:try_s .. :try_e} :err
    const-string v0, "ok"
    return-object v0
    :err
    move-exception v0
    invoke-virtual {v0}, Ljava/lang/Throwable;->toString()Ljava/lang/String;
    move-result-object v0
    return-object v0
.end method

.method public openUrl(Ljava/lang/String;)V
    .locals 3
    .annotation runtime Landroid/webkit/JavascriptInterface;
    .end annotation
    new-instance v0, Landroid/content/Intent;
    const-string v1, "android.intent.action.VIEW"
    invoke-static {p1}, Landroid/net/Uri;->parse(Ljava/lang/String;)Landroid/net/Uri;
    move-result-object v2
    invoke-direct {v0, v1, v2}, Landroid/content/Intent;-><init>(Ljava/lang/String;Landroid/net/Uri;)V
    iget-object v1, p0, Lat/klinglerteam/arbeit/Bridge;->act:Lat/klinglerteam/arbeit/MainActivity;
    invoke-virtual {v1, v0}, Lat/klinglerteam/arbeit/MainActivity;->go(Landroid/content/Intent;)V
    return-void
.end method

.method public print()V
    .locals 2
    .annotation runtime Landroid/webkit/JavascriptInterface;
    .end annotation
    iget-object v0, p0, Lat/klinglerteam/arbeit/Bridge;->act:Lat/klinglerteam/arbeit/MainActivity;
    const/4 v1, 0x0
    invoke-virtual {v0, v1}, Lat/klinglerteam/arbeit/MainActivity;->go(Landroid/content/Intent;)V
    return-void
.end method
