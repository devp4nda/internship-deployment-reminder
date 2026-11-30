package com.example.internship_deployment_reminder;

import java.time.LocalDate;
import java.time.LocalDateTime;
import java.time.LocalTime;
import java.util.ArrayList;
import java.util.List;
import java.util.Set;

/** Date rules shared by the Android alarm planner and its unit tests. */
public final class ReminderLogic {
    public static final class Culmination {
        public final String key;
        public final LocalDate date;
        public final boolean confirmed, eligible;
        public Culmination(String key, LocalDate date, boolean confirmed, boolean eligible) {
            this.key = key; this.date = date; this.confirmed = confirmed; this.eligible = eligible;
        }
    }
    public static List<Culmination> culminations(List<Culmination> events, LocalDate date) {
        List<Culmination> result = new ArrayList<>();
        for (Culmination event : events) {
            if (event.eligible && (event.date.equals(date) || event.date.equals(date.plusDays(1)))) result.add(event);
        }
        return result;
    }
    public static String morningBody(List<Group> groups, List<Culmination> events, LocalDate date) {
        List<String> parts = new ArrayList<>();
        int startsToday = 0, confirmedToday = 0, confirmedTomorrow = 0, suggested = 0;
        for (Group group : groups) if (group.start.equals(date)) startsToday++;
        if (startsToday > 0) parts.add(startsToday + (startsToday == 1 ? " group starts today" : " groups start today"));
        int startsTomorrow = groups.size() - startsToday;
        if (startsTomorrow > 0) parts.add(startsTomorrow + (startsTomorrow == 1 ? " group starts tomorrow" : " groups start tomorrow"));
        for (Culmination event : events) {
            if (!event.confirmed) suggested++;
            else if (event.date.equals(date)) confirmedToday++;
            else confirmedTomorrow++;
        }
        if (confirmedToday > 0) parts.add(confirmedToday + (confirmedToday == 1 ? " confirmed culmination today" : " confirmed culminations today"));
        if (confirmedTomorrow > 0) parts.add(confirmedTomorrow + (confirmedTomorrow == 1 ? " confirmed culmination tomorrow" : " confirmed culminations tomorrow"));
        if (suggested > 0) parts.add("Confirm culmination schedule: " + suggested + (suggested == 1 ? " unconfirmed suggestion" : " unconfirmed suggestions") + " for today/tomorrow");
        return String.join(" · ", parts);
    }
    public static final class Group {
        public final String key;
        public final LocalDate start;
        public final List<String> assignments;
        public Group(String key, LocalDate start, List<String> assignments) {
            this.key = key; this.start = start; this.assignments = assignments;
        }
        public int remaining(Set<String> confirmed) {
            int count = 0;
            for (String id : assignments) if (!confirmed.contains(id)) count++;
            return count;
        }
    }

    public static List<Group> morning(List<Group> groups, LocalDate date) {
        List<Group> result = new ArrayList<>();
        LocalDate tomorrow = date.plusDays(1);
        for (Group group : groups) {
            if (group.start.equals(date) || group.start.equals(tomorrow)) {
                result.add(group);
            }
        }
        return result;
    }

    public static List<Group> followUp(List<Group> groups, Set<String> confirmed, LocalDate date) {
        List<Group> result = new ArrayList<>();
        for (Group group : groups) {
            if (!group.start.isAfter(date) && group.remaining(confirmed) > 0) result.add(group);
        }
        return result;
    }

    public static LocalDateTime nextMorning(List<Group> groups, LocalDateTime now, LocalTime time) {
        return nextMorning(groups, java.util.Collections.emptyList(), now, time);
    }
    public static LocalDateTime nextMorning(List<Group> groups, List<Culmination> events, LocalDateTime now, LocalTime time) {
        LocalDateTime next = null;
        for (Group group : groups) {
            LocalDateTime start = group.start.atTime(time);
            next = earlierFuture(next, start.minusDays(1), now);
            next = earlierFuture(next, start, now);
        }
        for (Culmination event : events) {
            if (!event.eligible) continue;
            LocalDateTime at = event.date.atTime(time);
            next = earlierFuture(next, at.minusDays(1), now);
            next = earlierFuture(next, at, now);
        }
        return next;
    }

    public static LocalDateTime nextFollowUp(List<Group> groups, Set<String> confirmed, LocalDateTime now, LocalTime time) {
        LocalDate first = null;
        for (Group group : groups) {
            if (group.remaining(confirmed) > 0 && (first == null || group.start.isBefore(first))) first = group.start;
        }
        if (first == null) return null;
        LocalDate date = first.isAfter(now.toLocalDate()) ? first : now.toLocalDate();
        LocalDateTime at = date.atTime(time);
        return at.isAfter(now) ? at : date.plusDays(1).atTime(time);
    }
    private static LocalDateTime earlierFuture(
            LocalDateTime current, LocalDateTime candidate, LocalDateTime now) {
        return candidate.isAfter(now) && (current == null || candidate.isBefore(current))
                ? candidate : current;
    }

    private ReminderLogic() {}
}
