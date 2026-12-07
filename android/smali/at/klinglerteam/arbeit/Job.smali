.class public Lat/klinglerteam/arbeit/Job;
.super Ljava/lang/Object;
.implements Ljava/lang/Runnable;

.field public act:Lat/klinglerteam/arbeit/MainActivity;
.field public intent:Landroid/content/Intent;

.method public constructor <init>(Lat/klinglerteam/arbeit/MainActivity;Landroid/content/Intent;)V
    .locals 0
    invoke-direct {p0}, Ljava/lang/Object;-><init>()V
    iput-object p1, p0, Lat/klinglerteam/arbeit/Job;->act:Lat/klinglerteam/arbeit/MainActivity;
    iput-object p2, p0, Lat/klinglerteam/arbeit/Job;->intent:Landroid/content/Intent;
    return-void
.end method

.method public run()V
    .locals 4
    iget-object v0, p0, Lat/klinglerteam/arbeit/Job;->act:Lat/klinglerteam/arbeit/MainActivity;
    iget-object v1, p0, Lat/klinglerteam/arbeit/Job;->intent:Landroid/content/Intent;
    :try_s
    if-eqz v1, :print
    invoke-virtual {v0, v1}, Landroid/app/Activity;->startActivity(Landroid/content/Intent;)V
    return-void
    :print
    const-string v1, "print"
    invoke-virtual {v0, v1}, Landroid/app/Activity;->getSystemService(Ljava/lang/String;)Ljava/lang/Object;
    move-result-object v1
    check-cast v1, Landroid/print/PrintManager;
    iget-object v2, v0, Lat/klinglerteam/arbeit/MainActivity;->web:Landroid/webkit/WebView;
    const-string v3, "Arbeitsnachweis"
    invoke-virtual {v2, v3}, Landroid/webkit/WebView;->createPrintDocumentAdapter(Ljava/lang/String;)Landroid/print/PrintDocumentAdapter;
    move-result-object v2
    const/4 v0, 0x0
    invoke-virtual {v1, v3, v2, v0}, Landroid/print/PrintManager;->print(Ljava/lang/String;Landroid/print/PrintDocumentAdapter;Landroid/print/PrintAttributes;)Landroid/print/PrintJob;
    :try_e
    .catch Ljava/lang/Throwable; {:try_s .. :try_e} :err
    return-void
    :err
    return-void
.end method
