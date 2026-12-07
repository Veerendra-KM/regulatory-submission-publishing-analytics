# 25 Advanced SQL Interview Questions

Use PostgreSQL and the `regops` schema. Questions are ordered from analytical SQL to data-quality and workflow reasoning. Try to solve them before looking up a solution.

1. Find the five authorities with the highest number of submissions.
2. Calculate month-over-month submission intake growth using `LAG()`.
3. Calculate first-attempt validation pass rate by authority and submission type.
4. Identify sequences that failed validation on attempt 1 but passed on a later attempt.
5. Calculate the average number of validation attempts per sequence.
6. Find publishers with the highest number of currently active submissions.
7. Rank publishers by completed task volume within each team using `DENSE_RANK()`.
8. Calculate median publishing task duration using `PERCENTILE_CONT()`.
9. Find tasks completed after their due date and calculate days late.
10. Calculate submission timeliness percentage by authority.
11. Find products with the largest number of overdue submissions.
12. Calculate rework rate by publishing task type.
13. Find sequences with no validation record.
14. Find submissions with a sequence-number gap in their eCTD lifecycle.
15. Identify duplicate or out-of-order workflow milestones.
16. Calculate workload distribution and each publisher's share of open tasks.
17. Find the longest-running open submission using `CURRENT_DATE`.
18. Calculate rolling three-month submission volume using a window frame.
19. Compare validation error counts between validation tools.
20. Find the most common validation profile and its pass rate.
21. Calculate average time from request receipt to publishing start.
22. Calculate average time from publishing completion to transmission.
23. Find submissions acknowledged within a chosen number of days after transmission.
24. Create a CTE that classifies submissions as On Track, At Risk, or Overdue.
25. Build an executive KPI query combining volume, timeliness, validation quality and open workload.

## Interview discussion prompts

For each query, be ready to explain:
- What is the grain of each table?
- Could a one-to-many join inflate the result?
- How do NULL values affect the calculation?
- What assumptions are you making about status and date fields?
- How would you validate the result with test cases?
- Which KPI definition would you confirm with Regulatory Operations before publishing a dashboard?
