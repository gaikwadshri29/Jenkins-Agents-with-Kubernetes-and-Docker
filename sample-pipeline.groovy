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
