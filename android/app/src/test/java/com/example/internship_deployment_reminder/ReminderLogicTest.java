package com.example.internship_deployment_reminder;
import static org.junit.Assert.assertEquals;
import static org.junit.Assert.assertNull;
import java.time.LocalDate;
import java.time.LocalDateTime;
import java.time.LocalTime;
import java.util.*;
import org.junit.Test;
public class ReminderLogicTest {
    private static final LocalDate TODAY = LocalDate.of(2026, 10, 18);
    private static final LocalTime MORNING = LocalTime.of(7, 0);
    private static ReminderLogic.Group group(String key, LocalDate start, String... ids) {
        return new ReminderLogic.Group(key, start, Arrays.asList(ids));
    }
    private static Set<String> confirmed(String... ids) { return new HashSet<>(Arrays.asList(ids)); }
    @Test public void todayAndTomorrowAreSelectedAcrossYearBoundary() {
        LocalDate date = LocalDate.of(2026, 12, 31);
        ReminderLogic.Group today = group("today", date, "a");
        ReminderLogic.Group tomorrow = group("tomorrow", date.plusDays(1), "b");
        assertEquals(Arrays.asList(today, tomorrow), ReminderLogic.morning(Arrays.asList(
                group("old", date.minusDays(1), "c"), today, tomorrow,
                group("later", date.plusDays(2), "d")), date));
    }
    @Test public void partialReportingExcludesFutureAndCompletedGroups() {
        ReminderLogic.Group partial = group("partial", TODAY.minusDays(5), "a", "b");
        assertEquals(Collections.singletonList(partial), ReminderLogic.followUp(Arrays.asList(
                partial, group("done", TODAY, "c"), group("future", TODAY.plusDays(1), "d")),
                confirmed("a", "c"), TODAY));
    }
    @Test public void summariesSkipAlreadyReachedAlarmTimes() {
        assertEquals(TODAY.plusDays(1).atTime(MORNING), ReminderLogic.nextMorning(
                Collections.singletonList(group("tomorrow", TODAY.plusDays(1), "a")),
                TODAY.atTime(8, 0), MORNING));
        assertNull(ReminderLogic.nextMorning(Collections.singletonList(group("today", TODAY, "a")),
                TODAY.atTime(MORNING), MORNING));
    }
    @Test public void expiredAndEmptyPlansHaveNoMorningAlarm() {
        assertNull(ReminderLogic.nextMorning(Collections.emptyList(), TODAY.atStartOfDay(), MORNING));
        assertNull(ReminderLogic.nextMorning(Collections.singletonList(
                group("old", TODAY.minusDays(1), "a")), TODAY.atStartOfDay(), MORNING));
    }
    @Test public void followUpMovesToTomorrowAfterItsConfiguredTime() {
        LocalTime time = LocalTime.of(17, 0);
        List<ReminderLogic.Group> groups = Collections.singletonList(group("old", TODAY.minusDays(9), "a"));
        assertEquals(TODAY.atTime(time), ReminderLogic.nextFollowUp(groups, confirmed(), TODAY.atTime(12, 0), time));
        assertEquals(TODAY.plusDays(1).atTime(time),
                ReminderLogic.nextFollowUp(groups, confirmed(), TODAY.atTime(time), time));
    }
    @Test public void lastConfirmationRemovesFollowUp() {
        assertNull(ReminderLogic.nextFollowUp(Collections.singletonList(group("done", TODAY, "a", "b")),
                confirmed("a", "b"), TODAY.atStartOfDay(), LocalTime.of(17, 0)));
    }
    @Test public void futureFollowUpStartsOnDeploymentDate() {
        assertEquals(TODAY.plusDays(4).atTime(17, 0), ReminderLogic.nextFollowUp(
                Collections.singletonList(group("future", TODAY.plusDays(4), "a")),
                confirmed(), TODAY.atTime(18, 0), LocalTime.of(17, 0)));
    }
    @Test public void linearPlannerPreservesOriginalRulesForUnsortedDuplicateAndPastStarts() {
        Random random = new Random(20261018);
        for (int example = 0; example < 300; example++) {
            List<ReminderLogic.Group> groups = new ArrayList<>();
            TreeSet<LocalDate> dates = new TreeSet<>();
            for (int index = random.nextInt(20); index > 0; index--) {
                LocalDate start = TODAY.plusDays(random.nextInt(1000) - 500);
                groups.add(group("synthetic-" + index, start, "a"));
                dates.add(start); dates.add(start.minusDays(1));
            }
            LocalDateTime now = TODAY.plusDays(random.nextInt(400) - 200)
                    .atTime(random.nextInt(24), random.nextInt(60));
            LocalTime time = LocalTime.of(random.nextInt(24), random.nextInt(60));
            LocalDateTime expected = null;
            for (LocalDate date : dates) {
                if (date.atTime(time).isAfter(now)) { expected = date.atTime(time); break; }
            }
            assertEquals(expected, ReminderLogic.nextMorning(groups, now, time));
        }
    }
}
