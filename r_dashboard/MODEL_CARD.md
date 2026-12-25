# Model Card: Synthetic Publishing Rework Classifier

## Model purpose
Demonstrate an end-to-end classification workflow for identifying task records associated with rework in a synthetic regulatory publishing dataset.

## Intended use
Portfolio education, R programming practice, model evaluation demonstration and discussion of feature leakage.

## Out-of-scope use
Operational staffing, employee performance assessment, regulatory submission release decisions, GxP quality decisions, vendor qualification or any production workflow.

## Target
`rework_flag = Yes` when `rework_count > 0`; otherwise `No`.

Only started tasks (completed, in progress or blocked) are modelled, because a task that has not started cannot have rework.

## Predictors
Task name, priority, publisher team, publisher experience, sequence type, lifecycle operation, publishing tool, authority region and submission type.

## Excluded fields
Primary keys, sequence and submission identifiers, rework_count itself, task completion status and dates that could encode outcome information.

## Training and evaluation
The script uses a stratified 80/20 split, five-fold cross-validation on training data and a random forest classifier. It exports ROC AUC, accuracy, sensitivity, specificity, held-out predictions, a confusion matrix and permutation variable importance.

## Data limitations
The source data is synthetic and repeatable. Its patterns are designed into the SQL generator and do not represent the complexity, prevalence, missingness or changing conditions of real regulatory publishing operations. Results cannot be generalized to real teams or authorities.

## Risks
- Synthetic patterns may create misleadingly strong or weak apparent relationships.
- Random splitting may overstate generalization when records share sequence or submission context.
- Class imbalance can make accuracy misleading.
- Feature importance is not causal explanation.
- The target is an observed synthetic label, not a verified root cause.

## Required work before any real-world use
Obtain approved, representative, de-identified historical data; define the prediction point and outcome window; validate on later time periods and unseen workflows; compare against simple baselines; review calibration, precision/recall and subgroup performance; conduct process-owner review; document change control and applicable quality-system requirements.
