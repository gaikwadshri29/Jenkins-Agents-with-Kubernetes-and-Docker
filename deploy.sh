#!/bin/bash

set -e

echo "Deploying Jenkins with Kubernetes dynamic agents..."

# Apply namespace
kubectl apply -f namespace.yaml

# Apply RBAC
kubectl apply -f rbac.yaml

# Apply PVC
kubectl apply -f pvc.yaml

# Apply Jenkins configuration
kubectl apply -f jenkins-config.yaml

# Apply Jenkins master
kubectl apply -f jenkins-master.yaml

echo "Waiting for Jenkins to be ready..."
kubectl wait --for=condition=available --timeout=300s deployment/jenkins-master -n jenkins

echo "Getting Jenkins service details..."
kubectl get svc jenkins-service -n jenkins

echo "To get Jenkins admin password, run:"
echo "kubectl exec -n jenkins deployment/jenkins-master -- cat /var/jenkins_home/secrets/initialAdminPassword"

echo "Deployment complete!"
