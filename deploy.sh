#!/usr/bin/env bash
# Déploie un load balancer, 2 applications et 1 base : bash deploy.sh
# Autre région : REGION=northeurope bash deploy.sh
# Tout supprimer (ressources payantes !) : az group delete --name rg-hello-mini
set -e
cd "$(dirname "$0")"
RG=rg-projet-lxp
export KUBECONFIG=./kubeconfig

# Connexion et création du cluster Kubernetes managé (AKS), s'il n'existe pas
az account show -o none 2>/dev/null || az login -o none
for p in ContainerService Compute Network; do az provider register -n "Microsoft.$p" --wait; done
az group create -n $RG -l "${REGION:-francecentral}" -o none
az aks show -g $RG -n aks -o none 2>/dev/null ||
  az aks create -g $RG -n aks --tier free --node-count 1 --no-ssh-key -o none
az aks get-credentials -g $RG -n aks -f $KUBECONFIG --overwrite-existing

# Mot de passe de la base : généré une seule fois et stocké dans un secret Kubernetes
kubectl get secret db >/dev/null 2>&1 ||
  kubectl create secret generic db --from-literal=password="$(od -An -N16 -tx1 /dev/urandom | tr -d ' \n')"

# Déploiement
kubectl apply -f k8s.yaml
kubectl rollout status deployment app --timeout=5m
kubectl rollout status deployment db --timeout=5m
kubectl wait service app --for=jsonpath='{.status.loadBalancer.ingress[0].ip}' --timeout=5m
IP=$(kubectl get service app -o jsonpath='{.status.loadBalancer.ingress[0].ip}')

sleep 15
kubectl get pods
echo "http://$IP"
for i in 1 2 3 4 5 6; do curl -s --max-time 10 "http://$IP"; done
