# One version, in one place: pyproject.toml.
VERSION := $(shell python3 -c "import tomllib; print(tomllib.load(open('pyproject.toml', 'rb'))['project']['version'])")
IMAGE ?= shop-model
GIT_SHA := $(shell git rev-parse --short HEAD 2>/dev/null || echo nogit)
SOURCE ?=
LABELS := $(if $(SOURCE),--label org.opencontainers.image.source=$(SOURCE))
GATE_SPLIT ?= holdout

.PHONY: install lint test validate gate build up version ci publish train register

install:
	python3 -m pip install -r requirements.txt
	python3 -m pip install --no-deps -e ".[dev]"

lint:
	ruff check src tests

test:
	pytest -q

validate:
	shop-validate

gate:
	shop-gate --split $(GATE_SPLIT)

build:
	docker build --build-arg APP_VERSION=$(VERSION) -t $(IMAGE):$(VERSION) -t $(IMAGE):$(VERSION)-$(GIT_SHA) $(LABELS) .

up:
	APP_VERSION=$(VERSION) docker compose up -d --build

version:
	@echo $(VERSION)

ci: lint test validate gate build

publish:
	docker push $(IMAGE):$(VERSION)
	docker push $(IMAGE):$(VERSION)-$(GIT_SHA)

train:
	shop-train


register: train
	shop-registry register

champion:
	shop-registry alias champion $(V)
	docker compose restart api

.PHONY: ask profile sales kg-version kg-release

ROUTE ?= both
SHOW ?=
BY ?= department
KG_VERSION := $(shell sed -n 's/^version: "\(.*\)"$$/\1/p' kg/schema.yaml)

ask:
	shop-ask questions --route $(ROUTE) $(SHOW)

profile:
	shop-ask profile

sales:
	shop-ask sales --by $(BY)

kg-version:
	@echo $(KG_VERSION)

kg-release: test
	@git diff --quiet HEAD || \
		{ echo "Commit your changes before releasing the knowledge."; exit 1; }
	git tag -a kg-v$(KG_VERSION) -m "Shop knowledge $(KG_VERSION)"
	@echo "Push the tag with: git push origin kg-v$(KG_VERSION)"
