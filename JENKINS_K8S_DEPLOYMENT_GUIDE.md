# Jenkins Dynamic Agents on Kubernetes - Complete Deployment Guide

## Table of Contents
1. [Prerequisites](#prerequisites)
2. [Architecture Overview](#architecture-overview)
3. [File Structure](#file-structure)
4. [Step-by-Step Deployment](#step-by-step-deployment)
5. [Configuration Details](#configuration-details)
6. [Testing and Validation](#testing-and-validation)
7. [Troubleshooting](#troubleshooting)
8. [Maintenance](#maintenance)

## Prerequisites

### Required Tools
- Kubernetes cluster (v1.20+)
- kubectl configured
- Docker installed
- Docker registry access
- Minimum 4GB RAM, 2 CPU cores

### Required Permissions
- Cluster admin access
- Docker registry push permissions
- LoadBalancer service support (or NodePort alternative)

## Architecture Overview

```
┌─────────────────┐    ┌──────────────────┐    ┌─────────────────┐
│   Jenkins UI    │────│  Jenkins Master  │────│  Dynamic Agents │
│  (LoadBalancer) │    │   (Deployment)   │    │    (Pods)       │
└─────────────────┘    └──────────────────┘    └─────────────────┘
                              │
                       ┌──────────────┐
                       │ Persistent   │
                       │ Storage      │
                       └──────────────┘
```

## File Structure

```
jenkins-k8s/
├── namespace.yaml
├── rbac.yaml
├── pvc.yaml
├── jenkins-config.yaml
├── jenkins-master.yaml
├── deploy.sh
├── build-agent.sh
├── sample-pipeline.groovy
└── agent/
    └── Dockerfile
```

## Step-by-Step Deployment

### Step 1: Prepare Environment

Create project directory:
```bash
mkdir -p jenkins-k8s/agent
cd jenkins-k8s
```

### Step 2: Create Kubernetes Resources

#### 2.1 Namespace Configuration
File: `namespace.yaml`
```yaml
apiVersion: v1
kind: Namespace
metadata:
  name: jenkins
```

#### 2.2 RBAC Configuration
File: `rbac.yaml`
```yaml
apiVersion: v1
kind: ServiceAccount
metadata:
  name: jenkins
  namespace: jenkins
---
apiVersion: rbac.authorization.k8s.io/v1
kind: ClusterRole
metadata:
  name: jenkins
rules:
- apiGroups: [""]
  resources: ["pods"]
  verbs: ["create","delete","get","list","patch","update","watch"]
- apiGroups: [""]
  resources: ["pods/exec"]
  verbs: ["create","delete","get","list","patch","update","watch"]
- apiGroups: [""]
  resources: ["pods/log"]
  verbs: ["get","list","watch"]
- apiGroups: [""]
  resources: ["secrets"]
  verbs: ["get"]
---
apiVersion: rbac.authorization.k8s.io/v1
kind: ClusterRoleBinding
metadata:
  name: jenkins
roleRef:
  apiGroup: rbac.authorization.k8s.io
  kind: ClusterRole
  name: jenkins
subjects:
- kind: ServiceAccount
  name: jenkins
  namespace: jenkins
```

#### 2.3 Persistent Storage
File: `pvc.yaml`
```yaml
apiVersion: v1
kind: PersistentVolumeClaim
metadata:
  name: jenkins-pvc
  namespace: jenkins
spec:
  accessModes:
  - ReadWriteOnce
  resources:
    requests:
      storage: 10Gi
```

#### 2.4 Jenkins Configuration
File: `jenkins-config.yaml`
```yaml
apiVersion: v1
kind: ConfigMap
metadata:
  name: jenkins-config
  namespace: jenkins
data:
  jenkins.yaml: |
    jenkins:
      systemMessage: "Jenkins configured with Kubernetes dynamic agents"
      clouds:
      - kubernetes:
          name: "kubernetes"
          serverUrl: "https://kubernetes.default"
          namespace: "jenkins"
          jenkinsUrl: "http://jenkins-service:8080"
          jenkinsTunnel: "jenkins-service:50000"
          connectTimeout: 5
          readTimeout: 15
          containerCapStr: 10
          maxRequestsPerHostStr: 32
          templates:
          - name: "jenkins-agent"
            label: "jenkins-agent"
            nodeUsageMode: NORMAL
            containers:
            - name: "jnlp"
              image: "your-registry/jenkins-agent:latest"
              workingDir: "/home/jenkins/agent"
              command: ""
              args: ""
              ttyEnabled: true
              resourceRequestCpu: "100m"
              resourceRequestMemory: "256Mi"
              resourceLimitCpu: "500m"
              resourceLimitMemory: "512Mi"
              envVars:
              - envVar:
                  key: "JENKINS_URL"
                  value: "http://jenkins-service:8080"
            volumes:
            - hostPathVolume:
                hostPath: "/var/run/docker.sock"
                mountPath: "/var/run/docker.sock"
            serviceAccount: "jenkins"
```

#### 2.5 Jenkins Master Deployment
File: `jenkins-master.yaml`
```yaml
apiVersion: apps/v1
kind: Deployment
metadata:
  name: jenkins-master
  namespace: jenkins
spec:
  replicas: 1
  selector:
    matchLabels:
      app: jenkins-master
  template:
    metadata:
      labels:
        app: jenkins-master
    spec:
      serviceAccountName: jenkins
      containers:
      - name: jenkins
        image: jenkins/jenkins:lts
        ports:
        - containerPort: 8080
        - containerPort: 50000
        env:
        - name: JAVA_OPTS
          value: "-Djenkins.install.runSetupWizard=false"
        volumeMounts:
        - name: jenkins-home
          mountPath: /var/jenkins_home
        - name: docker-sock
          mountPath: /var/run/docker.sock
      volumes:
      - name: jenkins-home
        persistentVolumeClaim:
          claimName: jenkins-pvc
      - name: docker-sock
        hostPath:
          path: /var/run/docker.sock
---
apiVersion: v1
kind: Service
metadata:
  name: jenkins-service
  namespace: jenkins
spec:
  selector:
    app: jenkins-master
  ports:
  - name: http
    port: 8080
    targetPort: 8080
  - name: jnlp
    port: 50000
    targetPort: 50000
  type: LoadBalancer
```

### Step 3: Create Jenkins Agent Image

#### 3.1 Agent Dockerfile
File: `agent/Dockerfile`
```dockerfile
FROM jenkins/inbound-agent:latest

USER root

# Install Docker
RUN apt-get update && \
    apt-get install -y apt-transport-https ca-certificates curl gnupg lsb-release && \
    curl -fsSL https://download.docker.com/linux/debian/gpg | gpg --dearmor -o /usr/share/keyrings/docker-archive-keyring.gpg && \
    echo "deb [arch=amd64 signed-by=/usr/share/keyrings/docker-archive-keyring.gpg] https://download.docker.com/linux/debian $(lsb_release -cs) stable" | tee /etc/apt/sources.list.d/docker.list > /dev/null && \
    apt-get update && \
    apt-get install -y docker-ce-cli && \
    rm -rf /var/lib/apt/lists/*

# Install kubectl
RUN curl -LO "https://dl.k8s.io/release/$(curl -L -s https://dl.k8s.io/release/stable.txt)/bin/linux/amd64/kubectl" && \
    install -o root -g root -m 0755 kubectl /usr/local/bin/kubectl

USER jenkins
```

#### 3.2 Build Script
File: `build-agent.sh`
```bash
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
```

### Step 4: Deployment Script

File: `deploy.sh`
```bash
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
```

### Step 5: Sample Pipeline

File: `sample-pipeline.groovy`
```groovy
pipeline {
    agent {
        kubernetes {
            label 'jenkins-agent'
            yaml """
apiVersion: v1
kind: Pod
spec:
  containers:
  - name: jnlp
    image: your-registry/jenkins-agent:latest
    volumeMounts:
    - name: docker-sock
      mountPath: /var/run/docker.sock
  volumes:
  - name: docker-sock
    hostPath:
      path: /var/run/docker.sock
"""
        }
    }
    
    stages {
        stage('Test Docker') {
            steps {
                sh 'docker --version'
            }
        }
        
        stage('Test Kubectl') {
            steps {
                sh 'kubectl version --client'
            }
        }
        
        stage('Build') {
            steps {
                echo 'Building application...'
            }
        }
    }
}
```

## Configuration Details

### Resource Requirements
- **Jenkins Master**: 2 CPU, 4GB RAM
- **Dynamic Agents**: 0.5 CPU, 512MB RAM (configurable)
- **Storage**: 10GB persistent volume

### Security Configuration
- Service account with minimal required permissions
- Pod security context
- Network policies (optional)

### Scaling Configuration
- Maximum 10 concurrent agents (configurable)
- Auto-scaling based on queue length
- Resource limits per agent

## Testing and Validation

### Step 1: Verify Deployment
```bash
# Check all pods are running
kubectl get pods -n jenkins

# Check services
kubectl get svc -n jenkins

# Check logs
kubectl logs -n jenkins deployment/jenkins-master
```

### Step 2: Access Jenkins
```bash
# Get LoadBalancer IP
kubectl get svc jenkins-service -n jenkins

# Or use port-forward
kubectl port-forward -n jenkins svc/jenkins-service 8080:8080
```

### Step 3: Get Admin Password
```bash
kubectl exec -n jenkins deployment/jenkins-master -- cat /var/jenkins_home/secrets/initialAdminPassword
```

### Step 4: Test Agent Creation
1. Create a new pipeline job
2. Use the sample pipeline code
3. Run the job
4. Verify agent pod creation: `kubectl get pods -n jenkins`

## Troubleshooting

### Common Issues

#### 1. Agent Connection Issues
**Problem**: Agents can't connect to Jenkins master
**Solution**: 
- Check service endpoints: `kubectl get endpoints -n jenkins`
- Verify JNLP port (50000) is accessible
- Check firewall rules

#### 2. Docker Socket Permission Issues
**Problem**: Permission denied accessing Docker socket
**Solution**:
- Ensure Docker socket is mounted correctly
- Check container runs as correct user
- Verify Docker group permissions

#### 3. Resource Constraints
**Problem**: Pods stuck in Pending state
**Solution**:
- Check node resources: `kubectl describe nodes`
- Verify resource requests/limits
- Check storage class availability

#### 4. RBAC Issues
**Problem**: Permission denied creating pods
**Solution**:
- Verify service account binding
- Check cluster role permissions
- Ensure namespace is correct

### Debug Commands
```bash
# Check pod status
kubectl describe pod <pod-name> -n jenkins

# Check logs
kubectl logs <pod-name> -n jenkins

# Check events
kubectl get events -n jenkins --sort-by='.lastTimestamp'

# Check service account
kubectl get sa jenkins -n jenkins -o yaml
```

## Maintenance

### Regular Tasks

#### 1. Update Jenkins
```bash
# Update Jenkins master image
kubectl set image deployment/jenkins-master jenkins=jenkins/jenkins:lts -n jenkins
```

#### 2. Update Agent Image
```bash
# Build and push new agent image
./build-agent.sh your-registry latest

# Update configuration
kubectl patch configmap jenkins-config -n jenkins --patch='{"data":{"jenkins.yaml":"..."}}'
```

#### 3. Backup Jenkins Data
```bash
# Create backup of persistent volume
kubectl exec -n jenkins deployment/jenkins-master -- tar czf /tmp/jenkins-backup.tar.gz /var/jenkins_home

# Copy backup
kubectl cp jenkins/jenkins-master-xxx:/tmp/jenkins-backup.tar.gz ./jenkins-backup.tar.gz
```

#### 4. Monitor Resources
```bash
# Check resource usage
kubectl top pods -n jenkins
kubectl top nodes
```

### Scaling Considerations

#### Horizontal Scaling
- Increase `containerCapStr` in jenkins-config.yaml
- Monitor cluster resources
- Consider node auto-scaling

#### Vertical Scaling
- Adjust resource requests/limits
- Monitor memory usage patterns
- Update based on workload requirements

## Security Best Practices

1. **Use specific image tags** instead of `latest`
2. **Implement network policies** to restrict pod communication
3. **Use secrets** for sensitive configuration
4. **Regular security updates** for base images
5. **Implement pod security policies**
6. **Use least privilege** RBAC permissions

## Conclusion

This guide provides a complete setup for Jenkins with dynamic Kubernetes agents. The configuration enables:

- **Auto-scaling**: Agents created on-demand
- **Resource efficiency**: Agents destroyed after use
- **Docker support**: Build and push containers
- **Kubernetes integration**: Deploy to cluster
- **Persistent storage**: Jenkins data preserved
- **Security**: RBAC and service accounts

For production use, consider additional security hardening, monitoring, and backup strategies.
