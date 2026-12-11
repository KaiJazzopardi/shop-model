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

ci: lint test validate gate kg-check kg-validate retrieval-index build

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


STORE_SHA = $$(sha256sum kg/build/shop.nt | cut -c1-16)

kg-release: test kg-check
	@git diff --quiet HEAD || \
		{ echo "Commit your changes before releasing the knowledge."; exit 1; }
	git tag -a kg-v$(KG_VERSION) \
		-m "Shop knowledge $(KG_VERSION); store sha256 $(STORE_SHA)"
	@echo "Push the tag with: git push origin kg-v$(KG_VERSION)"

.PHONY: kg-load kg-count kg-ask kg-clean kg-check

kg-load:
	shop-kg load

kg-count:
	shop-kg count

kg-ask:
	shop-kg ask

kg-clean:
	rm -f kg/build/shop.nt

kg-check:
	shop-kg check

.PHONY: kg-try kg-infer kg-validate

BATCH ?=

kg-try:
	shop-intake try --batch $(BATCH)

kg-infer:
	shop-intake infer $(if $(BATCH),--batch $(BATCH))

kg-validate:
	shop-intake validate $(if $(BATCH),--batch $(BATCH))

.PHONY: kg-plan kg-accept kg-source kg-propose kg-publish

PRODUCT ?=

kg-plan:
	shop-supply plan --batch $(BATCH)

kg-accept:
	shop-supply accept --batch $(BATCH)

kg-source:
	shop-supply source $(if $(PRODUCT),--product $(PRODUCT))

kg-propose:
	shop-supply propose --batch $(BATCH)

kg-publish: kg-check
	shop-supply publish

.PHONY: retrieval-index retrieve retrieval-eval

Q ?= How do I clean the walnut serving board?
R ?= hybrid
K ?= 3
SUITE ?= main
NEURAL ?= 0
export Q R K SUITE

retrieval-index: kg-check kg-validate
	shop-graph-retrieve index

retrieve:
	shop-graph-retrieve search --query "$$Q" --route "$$R" --k "$$K"

retrieval-eval:
	shop-graph-retrieve eval --k "$$K" --suite "$$SUITE" $(if $(filter 1,$(NEURAL)),--neural)

.PHONY: retrieval-verify retrieval-serve

S ?= product/walnut-serving-board
P ?= madeOf
O ?= material/wood
export S P O

retrieval-verify:
	shop-graph-retrieve verify --subject "$$S" --predicate "$$P" --object "$$O"

retrieval-serve:
	uvicorn shop_model.retrieval_api:app --host 127.0.0.1 --port 8890
