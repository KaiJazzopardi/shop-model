# Shop Model

Predicts whether an item in the shop will sell based on its price.

## Requirements

Python 3.14 with virtual environment support.

On Ubuntu:

```bash
sudo apt install python3.14-venv
```

## Installation

Run these commands from the project root:

```bash
python3 -m venv .venv
source .venv/bin/activate
python3 -m pip install -r requirements.txt
python3 -m pip install -e ".[dev]"
cp env.example .env
```

## Testing

```bash
pytest
```

## Training

```bash
shop-train
```

The trained model is saved to `models/model.joblib`.

Shared configuration is stored in `config/config.yaml`, while machine-specific settings are stored in `.env`.

## Prediction API

Start the API server:

```bash
uvicorn shop_model.api:app --port 8888
```

The server loads the trained model from `models/model.joblib`.
Make sure you have run `shop-train` first.

In a second terminal, check that the API is running:

```bash
curl localhost:8888/health
```

Request a prediction:

```bash
curl localhost:8888/predict \
  -H "Content-Type: application/json" \
  -d '{"price": 20}'
```

Expected response:

```json
{"price":20.0,"probability_sold":0.675}
```

Interactive API documentation is available at:

http://localhost:8888/docs

Stop the server with Ctrl+C.

## Docker

Build the Docker image:

```bash
docker build -t shop-model:0.1 .
```

Start the container:

```bash
docker run -d --name shop-api -p 8888:8888 shop-model:0.1
```

Check that it's running:

```bash
docker ps
```

Test the API:

```bash
curl localhost:8888/health

curl localhost:8888/predict \
  -H "Content-Type: application/json" \
  -d '{"price":20}'
```

View container logs:

```bash
docker logs shop-api
docker logs -f shop-api
```

Stop and remove the container:

```bash
docker stop shop-api
docker rm shop-api
```

## Running with Docker Compose

Start the API and PostgreSQL database:

docker compose up -d --build

Check that both containers are running:

docker compose ps

Send a prediction:

curl -X POST localhost:8888/predict \
  -H "Content-Type: application/json" \
  -d '{"price": 8}'

View stored predictions:

docker compose exec db psql -U shop -d shop -c "SELECT * FROM predictions;"

View API logs:

docker compose logs -f api

Stop and remove the containers:

docker compose down

## Monitoring with Prometheus and Grafana

The project uses Docker Compose to run four services:

- **FastAPI** — serves predictions and exposes metrics.
- **PostgreSQL** — stores individual predictions.
- **Prometheus** — collects API metrics every 5 seconds.
- **Grafana** — visualises the collected metrics.

### Start the services

From the project root:

```bash
docker compose up -d --build
```

Check that all four services are running:

```bash
docker compose ps
```

### Access the services

| Service | URL (from Ubuntu) |
|---|---|
| FastAPI documentation | http://localhost:8888/docs |
| FastAPI metrics | http://localhost:8888/metrics |
| Prometheus | http://localhost:9090 |
| Grafana | http://localhost:3000 |

When accessing these services from the Mac, replace `localhost` with the Ubuntu VM's IP address (check using `hostname -I`).

In Grafana, navigate to **Dashboards → Model service**.

### Generate normal traffic

```bash
python3 monitoring/traffic.py --field price --mean 23 --sd 12 --duration 300
```

This simulates approximately five prediction requests per second, using prices centred around €23.

### Simulate data drift

```bash
python3 monitoring/traffic.py --field price --mean 35 --sd 12 --duration 300
```

This changes the average input price from €23 to €35 while maintaining the same standard deviation.

Observe the **Average Input Value** and **Input distribution** panels in Grafana to see the shift.

### Simulate an API outage

While generating traffic, run the following commands in a separate terminal:

```bash
docker compose stop api
```

After approximately 30 seconds:

```bash
docker compose start api
```

Observe how the request rate drops and recovers in Grafana.

### Stop the services

```bash
docker compose down
```

Docker Compose stops and removes the containers while preserving the named volumes. Avoid `docker compose down -v` unless you deliberately want to delete persisted data.

## The pipeline

The Makefile defines a reproducible pipeline for checking and building the project.

| Command | Description |
|---|---|
| `make install` | Install dependencies and the package |
| `make lint` | Check source code using Ruff |
| `make test` | Run unit tests using pytest |
| `make validate` | Validate the datasets against a schema |
| `make gate` | Evaluate the model against the frozen holdout |
| `make gate GATE_SPLIT=random` | Evaluate using the random test split |
| `make build` | Build and tag the Docker image |
| `make up` | Build and start the Docker Compose services |
| `make version` | Display the version from pyproject.toml |
| `make ci` | Run the complete CI pipeline |

The CI pipeline executes the following steps in order:

Lint → Test → Validate → Gate → Build

If any step fails, the pipeline stops.

The project version is maintained in `pyproject.toml`. Docker images are tagged with both the project version and the version combined with the Git commit hash.

## Continuous integration

GitHub Actions automatically runs the CI pipeline on every push and pull request using `make ci`.

The pipeline performs:

- Linting with Ruff.
- Automated testing with pytest and Hypothesis.
- Data validation with Pandera.
- Model evaluation against a frozen holdout dataset.
- Versioned Docker image building.

The main branch is protected by required CI status checks.

### Continuous delivery

When the pipeline passes on a push to main, the Docker image is automatically published to GitHub Container Registry (GHCR).

Registry: `ghcr.io/kaijazzopardi/shop-model`

Each image receives two tags: the application version and the application version combined with the Git commit hash.

### Releasing a new version

1. Update the version in `pyproject.toml`.
2. Commit and push the changes to a branch.
3. Create a pull request.
4. Merge into main once all required CI checks pass.

GitHub Actions automatically builds and publishes the new version.

### Downloading the published image

`docker pull ghcr.io/kaijazzopardi/shop-model:0.4.0`

The published image must be compatible with the target machine's architecture.

## Experiment Tracking and Model Registry (Stage 14)

### Start the services

Start the API, PostgreSQL and MLflow:

```bash
docker compose up -d --build
```

To also start Prometheus and Grafana:

```bash
docker compose --profile monitoring up -d
```

Access the MLflow interface at http://localhost:5000.

### Train and track models

Activate the Python virtual environment:

```bash
source .venv/bin/activate
```

Train using the default configuration:

```bash
make train
```

Alternatively, override the training window:

```bash
shop-train --train-start none
shop-train --train-start 2026-06-01
shop-train --train-start 2026-08-03
```

Each run records parameters, holdout metrics, Git state, dataset fingerprints, quality gate results and the trained model in MLflow.

### Register models

Ensure that the training code is committed before training a model intended for registration.

Train and register a model:

```bash
make register
```

Alternatively, register the latest recorded run:

```bash
shop-registry register
```

Register a specific existing run:

```bash
shop-registry register --run-id RUN_ID
```

The registration script rejects models that fail the quality gate or were trained with uncommitted tracked changes.

### Manage model aliases

Assign or move aliases:

```bash
shop-registry alias champion 2
shop-registry alias challenger 1
```

Display registered versions and aliases:

```bash
shop-registry show
```

Model versions remain fixed, while aliases can be reassigned without retraining models.

### Persistent storage

- PostgreSQL `mlflow` database: experiment and registry metadata.
- Docker `mlflow-artifacts` volume: trained models and associated artifacts.
- Docker `db-data` volume: PostgreSQL database storage.

## Serving Models from the Registry (Stage 15)

The application image contains code and dependencies only. The trained model is retrieved from the MLflow registry when the API starts.

Application versions and model versions are managed independently.

### Start the application

```bash
make up
```

### Liveness and readiness

```bash
curl -i localhost:8888/health
curl -i localhost:8888/ready
```

- `/health`: Indicates whether the API process is running.
- `/ready`: Indicates whether a model has been successfully loaded. Returns HTTP 503 until the application is ready.
- `/predict`: Returns HTTP 503 if no model is loaded.

The API loads the model in a background thread and retries after five seconds if loading fails.

### Model rollback

Switch to a previous registered model version:

```bash
make champion V=1
```

This moves the champion alias and restarts the API without rebuilding the Docker image or retraining the model.

Verify the deployed model:

```bash
curl -i localhost:8888/ready
```

Restore Version 2:

```bash
make champion V=2
```

The API resolves the champion alias only during startup. Changing the alias alone does not change the model currently being served.

### Prediction traceability

Each prediction returns its exact registered model version, which is also stored in PostgreSQL.

Inspect recent predictions:

```bash
docker compose exec db psql -U shop -d shop -c "SELECT price, probability, model_version FROM predictions ORDER BY id DESC LIMIT 3;"
```

The registered version can be traced back to its original MLflow run, training parameters, evaluation metrics, Git commit and dataset fingerprints.

## The knowledge layer

The files in `kg/` describe products, categories, materials, and their relationships.
Changes go through a pull request. CI checks the files against the catalogue schema
and verifies that the catalogue gives the expected answers to the shop’s questions.

The catalogue has its own version in `kg/schema.yaml`. To release a reviewed change,
update that version and run `make kg-release` from a clean working tree. This runs
the tests and creates an annotated Git tag such as `kg-v1.0`. Publish the tag with
`git push origin kg-v1.0`, using the new version when it changes.

## The knowledge graph

Run `make kg-check` to rebuild `kg/build/shop.nt` from the catalogue and listing
history, verify that reloading produces the same file, and run the SPARQL checks.

To restore a release, start from a clean working tree on a separate branch.
Run `git restore --source kg-v1.0 -- kg/` to restore the catalogue files from
that tag, then run `make kg-check`. Compare the printed fingerprint with
`git tag -n kg-v1.0` to verify that the rebuilt graph matches the release.

## The ontology and the shapes

`kg/ontology.ttl` defines what shop relationships mean. Run `make kg-infer`
to see what facts follow from those definitions.

`kg/shapes.ttl` defines what valid catalogue records must look like.
Run `make kg-validate` to check the shop's catalogue, or
`make kg-validate BATCH=incoming/harbour-cookware.csv` to test an incoming
batch before acceptance. CI runs validation on the shop's catalogue.

## Accepting a batch

Review `kg/supplier_map.csv` to decide which supplier IDs are new products
and which match existing products. Record approved field changes in
`incoming/<batch>.corrections.csv`. The rules in `kg/shapes.ttl` must pass
before the importer writes the accepted products and their source records.

Run `make kg-plan BATCH=incoming/harbour-cookware.csv` to preview the decisions.
Run `make kg-accept BATCH=incoming/harbour-cookware.csv` to apply them.

To verify a rollback, start from a clean working tree on a temporary branch.
Restore the catalogue with `git restore --source kg-v1.0 -- kg/`, run
`make kg-check`, and compare the fingerprint with `git tag -n kg-v1.0`.

## Stage 20 — Document retrieval

`retrieval/documents.yaml` contains 24 passages, with reviewed links to catalogue
entities where relevant. `make retrieval-index` builds a reproducible snapshot
tied to catalogue v1.1 and document collection v1.0.

Run `make retrieve R=vector` for TF–IDF or `make retrieve R=dense` for LSA.
Use `make retrieval-eval K=3 SUITE=main` or `SUITE=challenge` to compare them.

Both routes scored 0.567 recall@3 on the main suite. On the challenge suite,
TF–IDF scored 0.583 and LSA scored 0.292. Neither retrieved the general timber
care note for the original walnut-board question, and both returned passages
for both unanswerable challenge questions.

## Stage 21 — Graph retrieval and evidence service

`make retrieval-index` checks the catalogue, document links, and reviewed aliases.
`make retrieve R=graph` returns evidence with the graph paths it followed.
`make retrieve R=hybrid` uses text search when graph retrieval finds no evidence.
`make retrieval-verify` checks structured claims against the current graph.

At K=3, graph expansion raised main-suite recall from 0.133 for direct links
to 0.867. Hybrid reached 1.000 on the main suite and 0.917 on the challenge
suite, but returned passages for both unanswerable challenge questions.

`make retrieval-serve` runs the evidence API on 127.0.0.1:8890.
It returns passages, graph paths, and input fingerprints for another application
to use. It returns HTTP 503 when the index is stale.
