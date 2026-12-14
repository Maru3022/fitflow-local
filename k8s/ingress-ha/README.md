# FitFlow external NGINX ingress HA

This overlay installs the **F5 NGINX Ingress Controller (NGINX Open Source)** from
the official OCI Helm chart. It is intentionally separate from the single Nginx
container used by local Docker Compose.

## HA design

- Three ingress-controller replicas minimum, autoscaling to ten.
- Kubernetes Service type LoadBalancer: the cloud/load-balancer integration
  provisions the external L4 load balancer and distributes connections to ready
  NGINX controller pods.
- PodDisruptionBudget keeps at least two controller pods available during
  voluntary disruptions.
- Topology spread and preferred pod anti-affinity distribute replicas across
  zones and nodes when the cluster has them.
- Rolling updates, startup/readiness probes, graceful termination and Prometheus
  metrics are enabled.
- API Gateway remains behind a ClusterIP Service; Kubernetes distributes requests
  across its ready pods. The separate Gateway Deployment already declares two
  replicas and HPA (2-8). This overlay adds a PDB for it.

## Install / render

Requires a Kubernetes version supported by the pinned NGINX Ingress Controller
5.8.2 chart, Helm 3.19+, a cloud provider (or an independently operated
load-balancer implementation such as MetalLB), and a DNS name.

```bash
helm upgrade --install fitflow-ingress oci://ghcr.io/nginx/charts/nginx-ingress \
  --version 2.9.2 \
  --namespace nginx-ingress --create-namespace \
  --values k8s/ingress-ha/values.yaml

kubectl apply -f k8s/ingress-ha/api-gateway-pdb.yaml
kubectl apply -f k8s/ingress-ha/ingress.yaml
```

The chart creates an IngressClass named `nginx` with controller
`nginx.org/ingress-controller`. Existing Ingress resources using
`ingressClassName: nginx` are compatible with it.

## Required environment-specific work

1. Configure the cloud provider's external load balancer, or install and configure
   MetalLB on bare metal. Prefer a cloud-managed external load balancer or MetalLB
   in BGP mode with redundant peers for active-active external distribution. Without
   an implementation, a Service of type LoadBalancer stays pending and there is no public IP.
2. Point `api.fitflow.example.com` to the external load-balancer IP.
3. Create the `fitflow-api-tls` Secret in namespace `fitness-platform` with a
   valid certificate and key (or install cert-manager and issue it).
4. Use at least three worker nodes across two or more failure domains for meaningful
   ingress HA. With a single-node kind cluster, replica count does not provide
   node-level HA.
5. Ensure the Gateway Deployment uses a real immutable image tag and has at least
   two ready replicas. Do not deploy the example placeholder image.

This is declarative infrastructure, not a claim that an external load balancer,
DNS, TLS certificate, or multi-zone cluster already exists. Verify after install:

```bash
kubectl -n nginx-ingress get deploy,pods,svc,hpa,pdb
kubectl -n fitness-platform get ingress,svc,endpoints,pdb
kubectl -n nginx-ingress get svc fitflow-ingress-nginx-ingress-controller
```
