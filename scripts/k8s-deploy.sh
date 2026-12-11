#!/usr/bin/env bash
# Despliega ms-productos con Istio en un cluster de Kubernetes ya creado (kind).
# Lo usan los jobs deploy-staging y deploy-production del pipeline.
#
# Requisitos previos:
#   - cluster creado y kubectl apuntando a el
#   - imagen cargada en el cluster como ms-productos:local
#   - variables MYSQL_PASS y JWT_PASS con las claves generadas para este despliegue
set -euo pipefail

ISTIO_VERSION="${ISTIO_VERSION:-1.31.4}"
METRICS_SERVER_VERSION="${METRICS_SERVER_VERSION:-v0.7.2}"
: "${MYSQL_PASS:?Falta MYSQL_PASS}"
: "${JWT_PASS:?Falta JWT_PASS}"

echo "==> metrics-server (necesario para el HPA)"
kubectl apply -f "https://github.com/kubernetes-sigs/metrics-server/releases/download/${METRICS_SERVER_VERSION}/components.yaml"
kubectl patch -n kube-system deployment metrics-server --type=json \
  -p '[{"op":"add","path":"/spec/template/spec/containers/0/args/-","value":"--kubelet-insecure-tls"}]'

echo "==> Istio ${ISTIO_VERSION}"
if [[ ! -d "istio-${ISTIO_VERSION}" ]]; then
  curl -sSfL --proto "=https" --tlsv1.2 "https://github.com/istio/istio/releases/download/${ISTIO_VERSION}/istio-${ISTIO_VERSION}-linux-amd64.tar.gz" | tar -xz
fi
ISTIOCTL="./istio-${ISTIO_VERSION}/bin/istioctl"
"$ISTIOCTL" version --remote=false
# Perfil demo: istiod + ingress gateway, con access logs y recursos bajos (pensado para entornos de prueba)
"$ISTIOCTL" install --set profile=demo -y
# Prometheus de Istio: recolecta las metricas de red del mesh y las de Actuator
kubectl apply -f "istio-${ISTIO_VERSION}/samples/addons/prometheus.yaml"

echo "==> Namespace, configuracion y secretos"
kubectl apply -f k8s/00-namespace.yaml
# Las claves del archivo son solo para pruebas locales: se reemplazan por las generadas en este despliegue
sed -e "s/cambiar-esta-clave/${MYSQL_PASS}/" \
    -e "s/cambiar-jwt-secret-0123456789abcdef0123/${JWT_PASS}/" \
    k8s/01-config.yaml | kubectl apply -f -

echo "==> MySQL, ms-productos, HPA y reglas de Istio"
kubectl apply -f k8s/02-mysql.yaml
kubectl apply -f k8s/03-app.yaml
kubectl apply -f k8s/04-hpa.yaml
kubectl apply -f k8s/05-istio.yaml

echo "==> Esperando a que todo este listo"
kubectl -n istio-system rollout status deployment/istiod --timeout=180s
kubectl -n istio-system rollout status deployment/istio-ingressgateway --timeout=180s
kubectl -n istio-system rollout status deployment/prometheus --timeout=180s
kubectl -n app rollout status deployment/mysql --timeout=240s
kubectl -n app rollout status deployment/ms-productos --timeout=300s

echo "==> Verificando que los pods de ms-productos tengan el sidecar de Istio"
for pod in $(kubectl -n app get pods -l app=ms-productos -o jsonpath='{.items[*].metadata.name}'); do
  containers=$(kubectl -n app get pod "$pod" -o jsonpath='{.spec.initContainers[*].name} {.spec.containers[*].name}')
  if [[ " $containers " != *" istio-proxy "* ]]; then
    echo "El pod $pod no tiene el sidecar istio-proxy (contenedores: $containers)"
    exit 1
  fi
  echo "$pod: sidecar istio-proxy presente"
done

kubectl -n app get pods -o wide
kubectl -n app get hpa
kubectl -n app get gateways.networking.istio.io,virtualservices.networking.istio.io,destinationrules.networking.istio.io,peerauthentications.security.istio.io
