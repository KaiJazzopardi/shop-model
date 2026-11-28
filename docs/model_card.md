# Model card: shop_model, version 2

**Owner:** The shop's data team.

**Registered model:** `shop_model`

**Model version:** 2

**MLflow run ID:** `1913feaa5ee04668ae9e8e493762b3e9`

## Intended use

Estimates the probability that a newly listed item will sell, based on its price, to help the shop price new listings.

- **Users:** The shop's pricing staff, through the `/predict` API.
- **Not for:** Judging staff or customers, automatically setting prices without human review, or evaluating items outside the shop's catalogue.

## Model

Logistic regression using one feature: price including VAT at 18%.

- Training seed: 42
- Training code version: 0.5.0
- Serving application version at the time of writing: 0.6.0
- Git commit: `90f2578e6aa49b2e9cd94d918ae00ceb1b4b0caf`
- Git dirty: false

## Data

### Training

- Dataset: `data/prices_v2.csv`
- Training window: 3 August 2026 to 30 August 2026, following the premium range launch.
- Observations in training window: 60
- Observations used for fitting: 48
- SHA-256: `3204454704805475aed65f5c535fec764ca3f5c7aeb2a331f2e2d6dcbc839e77`

### Evaluation

- Dataset: `data/holdout.csv`
- Frozen holdout period: 31 August to 25 October 2026
- Observations: 120
- SHA-256: `6f9f166ef89f71275397fdd2a8d5c5f3ce9544a79775944278824963aa072ec1`

The frozen holdout was not used for training.

The datasets do not contain information about seasons, promotions, item categories, stock levels or buyers.

## Metrics

Performance on the frozen holdout:

| Metric | Value |
|---|---:|
| Accuracy | 0.7667 |
| Precision | 0.7791 |
| Recall | 0.8816 |
| F1-score | 0.8272 |
| ROC-AUC | 0.8289 |

**Quality gate:**

- Metric: Accuracy
- Threshold: 0.70
- Result: Passed

The approximate 95% interval for accuracy is 0.683–0.842. Although the model passed the quality gate, this uncertainty means the pass is not secure.

Always predicting that an item will sell would achieve a baseline accuracy of 0.633.

Version 1, trained using data from June onwards, achieved an accuracy of 0.758. Version 2 was selected as champion because its training window corresponds to the premium range launch, a decision made before examining the holdout scores.

The model trained on all historical data achieved an accuracy of 0.617 and was not registered.

## Limitations

- Uses only one feature and does not consider the characteristics of individual items.
- Fitted on only 48 observations, resulting in considerable uncertainty.
- The observed price range is approximately €10–€81 including VAT. Predictions outside this range involve extrapolation.
- Trained on the four weeks following the premium range launch and may not generalise to future changes in customer behaviour.
- Should support, rather than replace, human pricing decisions.

## Monitoring

- Monitor the input-price histogram through Grafana.
- A sustained change in input prices may indicate data drift and trigger an investigation or retraining.
- The PostgreSQL `predictions` table records the exact registered model version responsible for every new registry-served prediction.
- Once actual sales outcomes become available, they can be matched against predictions to evaluate production performance.

## Rollback

To roll back to Version 1:

```bash
make champion V=1
```

This moves the champion alias and restarts the API without retraining the model or rebuilding the Docker image.

Only the model owner or the engineer on call should move the champion alias. The reason for the rollback should be recorded.

Verify the deployed model:

```bash
curl -i localhost:8888/ready
```

Confirm that subsequent predictions and their database records reference `shop_model/1`.

To restore Version 2:

```bash
make champion V=2
```
