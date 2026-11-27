# Keep Android AppWidgetProvider and WorkManager worker for Eleven11 Progress widget
-keep class com.eleven11.eleven11.Eleven11WidgetProvider { *; }
-keep class com.eleven11.eleven11.Eleven11WidgetRefreshWorker { *; }
-keep class es.antonborri.home_widget.** { *; }
-keepclassmembers class * extends androidx.work.ListenableWorker {
    public <init>(android.content.Context, androidx.work.WorkerParameters);
}
