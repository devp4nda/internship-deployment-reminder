package com.example.internship_deployment_reminder;

import android.app.AlarmManager;
import android.app.Notification;
import android.app.NotificationChannel;
import android.app.NotificationManager;
import android.app.PendingIntent;
import android.content.BroadcastReceiver;
import android.content.Context;
import android.content.Intent;
import android.content.SharedPreferences;
import android.database.Cursor;
import android.database.sqlite.SQLiteDatabase;
import org.json.JSONArray;
import org.json.JSONObject;
import java.io.File;
import java.time.LocalDate;
import java.time.LocalDateTime;
import java.time.LocalTime;
import java.time.ZoneId;
import java.time.ZonedDateTime;
import java.util.ArrayList;
import java.util.HashSet;
import java.util.List;
import java.util.Set;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;

/** Reads private local state at delivery; no network or student names in notifications. */
public final class DeploymentReminderReceiver extends BroadcastReceiver {
    private static final ZoneId MANILA = ZoneId.of("Asia/Manila");
    private static final String MORNING = "morning", FOLLOW_UP = "followUp";
    private static final String FIRE = "internship.reminder.FIRE", LATER = "internship.reminder.LATER";
    private static final int MORNING_ALARM = 21001, FOLLOW_UP_ALARM = 21002;
    private static final int MORNING_SNOOZE = 21101, FOLLOW_UP_SNOOZE = 21102;
    private static final int MORNING_NOTIFICATION = 22001, FOLLOW_UP_NOTIFICATION = 22002;
    private static final ExecutorService WORKER = Executors.newSingleThreadExecutor();

    private static final class State {
        String plan, projection, preferences;
        boolean enabled, followUp, restored, morningDirty;
        int snooze = 60;
        LocalTime morningTime = LocalTime.of(7, 0), followUpTime = LocalTime.of(17, 0);
        final List<ReminderLogic.Group> groups = new ArrayList<>();
        final List<ReminderLogic.Culmination> culminations = new ArrayList<>();
        final Set<String> confirmed = new HashSet<>();
    }

    private static String value(SQLiteDatabase db, String key) {
        try (Cursor cursor = db.query("preferences", new String[]{"value"}, "key = ?", new String[]{key}, null, null, null)) {
            return cursor.moveToFirst() ? cursor.getString(0) : null;
        }
    }

    private static State read(Context context) throws Exception {
        State state = new State();
        File file = context.getDatabasePath("deployments.db");
        if (!file.exists()) return state;
        try (SQLiteDatabase db = SQLiteDatabase.openDatabase(file.getPath(), null, SQLiteDatabase.OPEN_READWRITE)) {
            db.beginTransactionNonExclusive();
            try {
                state.restored = "true".equals(value(db, "restore_reminders_pending"));
                state.morningDirty = "true".equals(value(db, "morning_dirty"));
                String active = value(db, "active_plan"), prefs = value(db, "reminders"), projection = value(db, "reminder_plan");
                state.projection = projection;
                state.preferences = prefs;
                if (active == null || prefs == null || projection == null) return state;
                JSONObject data = new JSONObject(projection), settings = new JSONObject(prefs);
                if (!active.equals(data.optString("plan"))) return state;
                // Only a projection written by the import/startup flow can activate alarms.
                state.plan = active;
                state.enabled = settings.optBoolean("enabled", false);
                state.followUp = settings.optBoolean("followUpEnabled", false);
                state.morningTime = LocalTime.of(settings.optInt("hour", 7), settings.optInt("minute", 0));
                state.followUpTime = LocalTime.of(settings.optInt("followUpHour", 17), settings.optInt("followUpMinute", 0));
                state.snooze = settings.optInt("snoozeMinutes", 60);
                JSONArray events = data.optJSONArray("culminations");
                if (settings.optBoolean("culminationEnabled", true) && events != null) {
                    for (int i = 0; i < events.length(); i++) {
                        JSONObject event = events.getJSONObject(i);
                        state.culminations.add(new ReminderLogic.Culmination(event.getString("key"),
                            LocalDate.parse(event.getString("date")), event.getBoolean("confirmed"), event.getBoolean("eligible")));
                    }
                }
                JSONArray groups = data.getJSONArray("groups");
                for (int i = 0; i < groups.length(); i++) {
                    JSONObject group = groups.getJSONObject(i);
                    List<String> ids = new ArrayList<>();
                    JSONArray assignments = group.getJSONArray("assignments");
                    for (int j = 0; j < assignments.length(); j++) ids.add(assignments.getString(j));
                    state.groups.add(new ReminderLogic.Group(group.getString("key"), LocalDate.parse(group.getString("start")), ids));
                }
                try (Cursor cursor = db.query("confirmations", new String[]{"assignment_id"}, "plan_id = ?", new String[]{active}, null, null, null)) {
                    while (cursor.moveToNext()) state.confirmed.add(cursor.getString(0));
                }
                db.setTransactionSuccessful();
            } finally { db.endTransaction(); }
        }
        return state;
    }

    private static PendingIntent alarm(Context context, String kind, int id, String plan) {
        Intent intent = new Intent(context, DeploymentReminderReceiver.class).setAction(FIRE)
            .putExtra("kind", kind).putExtra("plan", plan);
        return PendingIntent.getBroadcast(context, id, intent, PendingIntent.FLAG_UPDATE_CURRENT | PendingIntent.FLAG_IMMUTABLE);
    }

    private static void cancel(Context context, int id, String kind) {
        AlarmManager manager = context.getSystemService(AlarmManager.class);
        manager.cancel(alarm(context, kind, id, null));
    }

    private static void schedule(Context context, String kind, int id, String plan, ZonedDateTime at) {
        context.getSystemService(AlarmManager.class).setAndAllowWhileIdle(
            AlarmManager.RTC_WAKEUP, at.toInstant().toEpochMilli(), alarm(context, kind, id, plan));
    }

    public static synchronized int configure(Context context) throws Exception {
        State state = read(context);
        NotificationManager notifications = context.getSystemService(NotificationManager.class);
        cancel(context, MORNING_ALARM, MORNING);
        cancel(context, FOLLOW_UP_ALARM, FOLLOW_UP);
        SharedPreferences previous = context.getSharedPreferences("deployment_alarm_state", Context.MODE_PRIVATE);
        boolean changedPlan = !java.util.Objects.equals(previous.getString("plan", null), state.plan);
        boolean allowed = notifications.areNotificationsEnabled();
        if (state.morningDirty) {
            cancel(context, MORNING_SNOOZE, MORNING);
            notifications.cancel(MORNING_NOTIFICATION);
        }
        if (state.restored || changedPlan || !state.enabled || !allowed) {
            cancel(context, MORNING_SNOOZE, MORNING);
            cancel(context, FOLLOW_UP_SNOOZE, FOLLOW_UP);
            notifications.cancel(MORNING_NOTIFICATION);
            notifications.cancel(FOLLOW_UP_NOTIFICATION);
        }
        previous.edit().putString("plan", state.plan).apply();
        if (state.plan == null || !state.enabled) { acknowledgeReset(context, state); return 0; }
        if (!allowed) throw new IllegalStateException("Allow Android notifications to receive deployment reminders.");
        LocalDateTime now = ZonedDateTime.now(MANILA).toLocalDateTime();
        LocalDateTime morning = ReminderLogic.nextMorning(state.groups, state.culminations, now, state.morningTime);
        int count = 0;
        if (morning != null) { schedule(context, MORNING, MORNING_ALARM, state.plan, morning.atZone(MANILA)); count++; }
        LocalDateTime follow = state.followUp ? ReminderLogic.nextFollowUp(state.groups, state.confirmed, now, state.followUpTime) : null;
        if (follow != null) { schedule(context, FOLLOW_UP, FOLLOW_UP_ALARM, state.plan, follow.atZone(MANILA)); count++; }
        if (!state.followUp || ReminderLogic.followUp(state.groups, state.confirmed, now.toLocalDate()).isEmpty()) {
            cancel(context, FOLLOW_UP_SNOOZE, FOLLOW_UP);
            notifications.cancel(FOLLOW_UP_NOTIFICATION);
        }
        acknowledgeReset(context, state);
        return count;
    }

    // Boot recovery must acknowledge successful cleanup too; otherwise a pending
    // reset would cancel each newly delivered morning notification on configure.
    private static void acknowledgeReset(Context context, State state) {
        File file = context.getDatabasePath("deployments.db");
        if (!file.exists()) return;
        try (SQLiteDatabase db = SQLiteDatabase.openDatabase(file.getPath(), null, SQLiteDatabase.OPEN_READWRITE)) {
            db.beginTransaction();
            try {
                if (java.util.Objects.equals(state.projection, value(db, "reminder_plan")) &&
                    java.util.Objects.equals(state.preferences, value(db, "reminders"))) {
                    db.execSQL("UPDATE preferences SET value = 'false' WHERE key IN ('morning_dirty', 'restore_reminders_pending')");
                }
                db.setTransactionSuccessful();
            } finally { db.endTransaction(); }
        }
    }

    public static synchronized void snooze(Context context, String kind, String plan, int minutes) throws Exception {
        if (!MORNING.equals(kind) && !FOLLOW_UP.equals(kind)) throw new IllegalArgumentException("Unknown reminder type.");
        State state = read(context);
        if (!state.enabled || !java.util.Objects.equals(plan, state.plan) || (FOLLOW_UP.equals(kind) && !state.followUp)) return;
        if (minutes < 5 || minutes > 1440) throw new IllegalArgumentException("Invalid snooze interval.");
        schedule(context, kind, MORNING.equals(kind) ? MORNING_SNOOZE : FOLLOW_UP_SNOOZE, plan, ZonedDateTime.now(MANILA).plusMinutes(minutes));
        context.getSystemService(NotificationManager.class).cancel(MORNING.equals(kind) ? MORNING_NOTIFICATION : FOLLOW_UP_NOTIFICATION);
    }

    private static synchronized void deliver(Context context, String kind, String plan) throws Exception {
        State state = read(context);
        NotificationManager manager = context.getSystemService(NotificationManager.class);
        if (!state.enabled || !java.util.Objects.equals(state.plan, plan) || !manager.areNotificationsEnabled()) return;
        LocalDate date = ZonedDateTime.now(MANILA).toLocalDate();
        String title, body, channel;
        int id;
        if (MORNING.equals(kind)) {
            List<ReminderLogic.Group> groups = ReminderLogic.morning(state.groups, date);
            List<ReminderLogic.Culmination> events = ReminderLogic.culminations(state.culminations, date);
            if (groups.isEmpty() && events.isEmpty()) return;
            title = "Deployment overview";
            body = ReminderLogic.morningBody(groups, events, date);
            channel = "deployment_overview"; id = MORNING_NOTIFICATION;
        } else if (FOLLOW_UP.equals(kind) && state.followUp) {
            List<ReminderLogic.Group> groups = ReminderLogic.followUp(state.groups, state.confirmed, date);
            if (groups.isEmpty()) return;
            int remaining = 0;
            for (ReminderLogic.Group group : groups) remaining += group.remaining(state.confirmed);
            title = "Reporting confirmation review";
            body = remaining + " reporting " + (remaining == 1 ? "confirmation" : "confirmations")
                + " pending across " + groups.size() + " " + (groups.size() == 1 ? "group" : "groups") + ".";
            channel = "reporting_follow_up"; id = FOLLOW_UP_NOTIFICATION;
        } else return;
        manager.createNotificationChannel(new NotificationChannel(channel,
            MORNING.equals(kind) ? "Deployment overview" : "Reporting follow-up", NotificationManager.IMPORTANCE_DEFAULT));
        String payload = new JSONObject().put("plan", plan).put("kind", kind).put("date", date.toString()).toString();
        // Match the installed flutter_local_notifications Activity contract for Dart tap handling.
        Intent open = new Intent(context, MainActivity.class).setAction("SELECT_NOTIFICATION")
            .addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP | Intent.FLAG_ACTIVITY_CLEAR_TOP)
            .putExtra("notificationId", id).putExtra("payload", payload);
        PendingIntent view = PendingIntent.getActivity(context, id, open, PendingIntent.FLAG_UPDATE_CURRENT | PendingIntent.FLAG_IMMUTABLE);
        Intent laterIntent = new Intent(context, DeploymentReminderReceiver.class).setAction(LATER).putExtra("kind", kind).putExtra("plan", plan);
        PendingIntent later = PendingIntent.getBroadcast(context, id, laterIntent, PendingIntent.FLAG_UPDATE_CURRENT | PendingIntent.FLAG_IMMUTABLE);
        Notification notification = new Notification.Builder(context, channel)
            .setSmallIcon(R.drawable.ic_notification).setContentTitle(title).setContentText(body)
            .setStyle(new Notification.BigTextStyle().bigText(body)).setVisibility(Notification.VISIBILITY_PRIVATE)
            .setCategory(Notification.CATEGORY_REMINDER).setAutoCancel(true).setContentIntent(view)
            .addAction(new Notification.Action.Builder(R.drawable.ic_notification, "View schedule", view).build())
            .addAction(new Notification.Action.Builder(R.drawable.ic_notification, "Remind later", later).build()).build();
        manager.cancel(id);
        manager.notify(id, notification);
    }

    @Override public void onReceive(Context context, Intent intent) {
        PendingResult pending = goAsync();
        Context app = context.getApplicationContext();
        WORKER.execute(() -> {
            try {
                if (LATER.equals(intent.getAction())) {
                    State state = read(app);
                    snooze(app, intent.getStringExtra("kind"), intent.getStringExtra("plan"), state.snooze);
                } else {
                    if (FIRE.equals(intent.getAction())) deliver(app, intent.getStringExtra("kind"), intent.getStringExtra("plan"));
                    configure(app);
                }
            } catch (Exception ignored) {
                // The next foreground refresh/boot retries scheduling; never log private plan contents.
            } finally { pending.finish(); }
        });
    }
}
