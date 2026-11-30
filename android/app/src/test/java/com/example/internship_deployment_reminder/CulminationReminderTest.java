package com.example.internship_deployment_reminder;

import org.junit.Test;
import java.time.LocalDate;
import java.time.LocalDateTime;
import java.time.LocalTime;
import java.util.Arrays;
import java.util.Collections;
import java.util.List;
import static org.junit.Assert.*;

public class CulminationReminderTest {
    private final LocalDate date = LocalDate.of(2026, 11, 20);
    private ReminderLogic.Culmination event(String key, int offset, boolean confirmed, boolean eligible) {
        return new ReminderLogic.Culmination(key, date.plusDays(offset), confirmed, eligible);
    }
    @Test public void onlyTodayAndTomorrowEligibleEventsAppear() {
        List<ReminderLogic.Culmination> events = Arrays.asList(
            event("past", -1, true, true), event("today", 0, true, true),
            event("suggested", 1, false, true), event("later", 2, true, true),
            event("cancelled_declined_or_attended", 0, true, false));
        List<ReminderLogic.Culmination> result = ReminderLogic.culminations(events, date);
        assertEquals(2, result.size());
        assertEquals("today", result.get(0).key);
        assertFalse(result.get(1).confirmed);
    }
    @Test public void culminationOnlyDaysScheduleWithoutDeploymentStarts() {
        LocalDateTime now = date.minusDays(1).atTime(6, 0);
        List<ReminderLogic.Culmination> events = Collections.singletonList(event("event", 0, true, true));
        assertEquals(date.minusDays(1).atTime(7, 0), ReminderLogic.nextMorning(
            Collections.emptyList(), events, now, LocalTime.of(7, 0)));
        assertEquals(date.atTime(7, 0), ReminderLogic.nextMorning(
            Collections.emptyList(), events, date.minusDays(1).atTime(8, 0), LocalTime.of(7, 0)));
        assertNull(ReminderLogic.nextMorning(Collections.emptyList(), events, date.atTime(8, 0), LocalTime.of(7, 0)));
    }
    @Test public void movedOrMutedEventsDoNotLeaveOldReminders() {
        LocalDateTime now = date.minusDays(1).atTime(6, 0);
        assertNull(ReminderLogic.nextMorning(Collections.emptyList(),
            Collections.singletonList(event("muted", 0, true, false)), now, LocalTime.of(7, 0)));
        assertTrue(ReminderLogic.culminations(Collections.singletonList(event("moved", 5, true, true)), date).isEmpty());
        assertEquals(date.plusDays(4).atTime(7, 0), ReminderLogic.nextMorning(Collections.emptyList(),
            Collections.singletonList(event("moved", 5, true, true)), now, LocalTime.of(7, 0)));
    }
    @Test public void mixedSummaryKeepsConfirmedAndSuggestedCountsSeparate() {
        ReminderLogic.Group group = new ReminderLogic.Group("private-key", date, Arrays.asList("private-student-1", "private-student-2"));
        String body = ReminderLogic.morningBody(Collections.singletonList(group), Arrays.asList(
            event("a", 0, true, true), event("b", 1, true, true), event("c", 0, false, true)), date);
        assertTrue(body.contains("1 group starts today"));
        assertTrue(body.contains("1 confirmed culmination today"));
        assertTrue(body.contains("1 confirmed culmination tomorrow"));
        assertTrue(body.contains("Confirm culmination schedule: 1"));
        assertTrue(body.contains("unconfirmed"));
        assertFalse(body.contains("private-student"));
        assertFalse(body.contains("private-key"));
    }
    @Test public void sameDateActivitiesRemainDistinctAndRebuildUsesCurrentDate() {
        List<ReminderLogic.Culmination> events = Arrays.asList(event("a", 0, true, true), event("b", 0, false, true));
        assertEquals(2, ReminderLogic.culminations(events, date).size());
        assertTrue(ReminderLogic.culminations(events, date.plusDays(1)).isEmpty());
        assertNull(ReminderLogic.nextMorning(Collections.emptyList(), Collections.emptyList(),
            date.atTime(6, 0), LocalTime.of(7, 0)));
    }
}
