#!/bin/bash

set -e

REGISTRY=${1:-"your-registry"}
TAG=${2:-"latest"}

echo "Building Jenkins agent image..."

cd agent
docker build -t ${REGISTRY}/jenkins-agent:${TAG} .

echo "Pushing to registry..."
docker push ${REGISTRY}/jenkins-agent:${TAG}

echo "Agent image built and pushed: ${REGISTRY}/jenkins-agent:${TAG}"
