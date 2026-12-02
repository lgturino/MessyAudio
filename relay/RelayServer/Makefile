REGISTRY := forgejo.mit.edu
USERNAME ?= turino14
IMAGE := $(REGISTRY)/$(USERNAME)/messyaudio-relay
TAG ?= latest

.PHONY: all build push deploy run clean login

all: deploy

build:
	podman build -t $(IMAGE):$(TAG) .

push:
	podman push $(IMAGE):$(TAG)

deploy: build push

run: build
	podman run --rm -p 9123:9123 $(IMAGE):$(TAG)

login:
	podman login $(REGISTRY)

clean:
	podman rmi $(IMAGE):$(TAG)

