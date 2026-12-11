$ErrorActionPreference = "Stop"

$checks = @()

function Add-Check {
    param(
        [string]$Name,
        [bool]$Passed,
        [string]$Details
    )

    $script:checks += [PSCustomObject]@{
        Check = $Name
        Result = if ($Passed) { "PASS" } else { "FAIL" }
        Details = $Details
    }
}

Write-Host "`n=== AUDITORIA DEL REPOSITORIO ===" -ForegroundColor Cyan

Add-Check "Dockerfile" `
    (Test-Path "Dockerfile") `
    "Archivo de construccion de imagen"

Add-Check "Docker Compose" `
    (Test-Path "compose.yaml") `
    "Configuracion de servicios locales"

Add-Check "Workflow CI" `
    (Test-Path ".github/workflows/ci.yml") `
    "Pipeline de integracion continua"

Add-Check "Kubernetes" `
    (Test-Path "k8s/03-app.yaml") `
    "Manifiesto de la aplicacion"

$jacocoConfigured = $false
if (Test-Path "pom.xml") {
    $jacocoConfigured = Select-String `
        -Path "pom.xml" `
        -Pattern '<minimum>0\.80</minimum>' `
        -Quiet
}

Add-Check "JaCoCo 80%" `
    $jacocoConfigured `
    "Umbral minimo de cobertura configurado"

Add-Check "CODEOWNERS" `
    ((Test-Path ".github/CODEOWNERS") -or (Test-Path "CODEOWNERS")) `
    "Responsables de revision"

Add-Check "Snyk" `
    (Test-Path ".snyk") `
    "Configuracion de seguridad"

# Busca un patron en un archivo; devuelve $false si el archivo no existe
function Test-Contains {
    param([string]$Path, [string]$Pattern)
    if (-not (Test-Path $Path)) { return $false }
    return [bool](Select-String -Path $Path -Pattern $Pattern -Quiet)
}

Add-Check "Dependabot" `
    (Test-Path ".github/dependabot.yml") `
    "Actualizacion automatica de dependencias"

Add-Check "Permisos minimos del workflow" `
    (Test-Contains ".github/workflows/ci.yml" "contents:\s*read") `
    "El GITHUB_TOKEN del CI solo tiene permisos de lectura por defecto"

Add-Check "Escaneo de imagen (Trivy)" `
    (Test-Contains ".github/workflows/ci.yml" "aquasec/trivy") `
    "La imagen se escanea antes de publicarse"

Add-Check "Escaneo de secretos (gitleaks)" `
    (Test-Contains ".github/workflows/ci.yml" "gitleaks") `
    "El historial se revisa en busca de secretos"

Add-Check "Pruebas dentro del contenedor" `
    (Test-Contains "Dockerfile" "AS test") `
    "El Dockerfile tiene una etapa que ejecuta las pruebas"

Add-Check "Contenedor sin root" `
    (Test-Contains "Dockerfile" "^USER\s+\S+") `
    "La imagen final corre con un usuario sin privilegios"

Add-Check "Limites de recursos en Kubernetes" `
    (Test-Contains "k8s/03-app.yaml" "limits:") `
    "El Deployment define limites de CPU y memoria"

Add-Check "Autoscaling (HPA)" `
    (Test-Path "k8s/04-hpa.yaml") `
    "Escalado automatico segun uso de CPU"

Add-Check "mTLS estricto (Istio)" `
    (Test-Contains "k8s/05-istio.yaml" "mode:\s*STRICT") `
    "El trafico hacia ms-productos va cifrado"

Add-Check "Sin claves reales en el repositorio" `
    ([string]::IsNullOrEmpty((git ls-files -- .env))) `
    "El archivo .env no esta versionado; solo .env.example"

Write-Host ""
$checks | Format-Table -AutoSize

$passed = @($checks | Where-Object { $_.Result -eq "PASS" }).Count
$failed = @($checks | Where-Object { $_.Result -eq "FAIL" }).Count

Write-Host "==================================" -ForegroundColor Cyan
Write-Host "Correctos: $passed" -ForegroundColor Green
Write-Host "Fallidos:  $failed" -ForegroundColor Red
Write-Host "==================================" -ForegroundColor Cyan

# En GitHub Actions, el resultado queda tambien en el resumen de la ejecucion
if ($env:GITHUB_STEP_SUMMARY) {
    $summary = @("### Auditoria del repositorio: $passed de $($checks.Count) controles correctos", "", "| Resultado | Control | Detalle |", "|---|---|---|")
    foreach ($c in $checks) {
        $icon = if ($c.Result -eq "PASS") { "PASS" } else { "FAIL" }
        $summary += "| $icon | $($c.Check) | $($c.Details) |"
    }
    $summary -join "`n" | Out-File -FilePath $env:GITHUB_STEP_SUMMARY -Append -Encoding utf8
}

if ($failed -gt 0) {
    Write-Host "Auditoria finalizada con observaciones." -ForegroundColor Yellow
    exit 1
}

Write-Host "Auditoria completada correctamente." -ForegroundColor Green
exit 0
