# Trato Hecho Mobile - lanzador del examen transversal.
# Uso: powershell -ExecutionPolicy Bypass -File demo.ps1 -Accion iniciar|pruebas|apk|detener
param([Parameter(Mandatory=$true)][ValidateSet("iniciar","pruebas","apk","detener")][string]$Accion)

$Raiz   = Split-Path -Parent $PSScriptRoot
$Api    = Join-Path $Raiz "backend\tratohecho-api"
$Apk    = Join-Path $Raiz "release\TratoHecho-release.apk"
$Pkg    = "com.example.tratohecho"
$Avd    = "Medium_Phone"

# --- Rutas (se buscan solas; editar aqui si el PC del laboratorio es distinto) ---
$Sdk = @($env:ANDROID_HOME, $env:ANDROID_SDK_ROOT, "D:\Android\Sdk", "$env:LOCALAPPDATA\Android\Sdk") | Where-Object { $_ -and (Test-Path "$_\platform-tools\adb.exe") } | Select-Object -First 1
$Jdk = @("C:\Program Files\Java\jdk-17", $env:JAVA_HOME, "C:\Program Files\Android\Android Studio\jbr") | Where-Object { $_ -and (Test-Path "$_\bin\java.exe") } | Select-Object -First 1
$Xampp = @("C:\xampp", "D:\xampp") | Where-Object { Test-Path "$_\mysql\bin\mysqld.exe" } | Select-Object -First 1
if ($Jdk) { $env:JAVA_HOME = $Jdk }
if (-not $env:GRADLE_USER_HOME -and (Test-Path "D:\Android\gradle-home")) { $env:GRADLE_USER_HOME = "D:\Android\gradle-home" }
$Adb = "$Sdk\platform-tools\adb.exe"

function Paso($t)  { Write-Host "`n== $t" -ForegroundColor Cyan }
function Ok($t)    { Write-Host "   OK  $t" -ForegroundColor Green }
function Falla($t) { Write-Host "   XX  $t" -ForegroundColor Red }
function PuertoAbierto($p) { [bool](Get-NetTCPConnection -LocalPort $p -State Listen -ErrorAction SilentlyContinue) }
function Esperar($cond, $seg) { for ($i=0; $i -lt $seg; $i++) { if (& $cond) { return $true }; Start-Sleep 1 }; return $false }
function ApiLista { try { (Invoke-WebRequest "http://localhost:8080/api/catalogos" -UseBasicParsing -TimeoutSec 3).StatusCode -eq 200 } catch { $false } }

function Contar($carpeta) {
    $t = 0; $f = 0
    Get-ChildItem "$carpeta\*.xml" -ErrorAction SilentlyContinue | ForEach-Object {
        $x = [xml](Get-Content $_.FullName -Raw)
        $s = $x.testsuite; $t += [int]$s.tests; $f += [int]$s.failures + [int]$s.errors
        Write-Host ("   {0,-55} {1} pruebas, {2} fallos" -f $s.name, $s.tests, ([int]$s.failures + [int]$s.errors))
    }
    return @($t, $f)
}

switch ($Accion) {
"iniciar" {
    Paso "Revisando herramientas"
    if ($Sdk)   { Ok "Android SDK: $Sdk" } else { Falla "No se encontro el Android SDK"; exit 1 }
    if ($Jdk)   { Ok "JDK: $Jdk" }         else { Falla "No se encontro JDK 17"; exit 1 }
    if (Test-Path $Apk) { Ok "APK firmado: $Apk" } else { Falla "Falta $Apk"; exit 1 }

    Paso "1/4 MySQL (localhost:3306)"
    if (PuertoAbierto 3306) { Ok "ya estaba encendido" }
    elseif ($Xampp) {
        Start-Process "$Xampp\mysql\bin\mysqld.exe" -ArgumentList "--defaults-file=$Xampp\mysql\bin\my.ini","--standalone" -WindowStyle Minimized
        if (Esperar { PuertoAbierto 3306 } 40) { Ok "MySQL encendido" } else { Falla "MySQL no arranco: abrir XAMPP y pulsar Start en MySQL"; exit 1 }
    } else { Falla "No hay XAMPP ni MySQL en 3306: encenderlo a mano"; exit 1 }

    Paso "2/4 Microservicio Spring Boot (localhost:8080)"
    if (ApiLista) { Ok "ya estaba encendido" }
    else {
        $log = Join-Path $env:TEMP "tratohecho-api.log"
        Start-Process "cmd.exe" -ArgumentList ("/c `"`"{0}\gradlew.bat`" bootRun --console=plain > `"{1}`" 2>&1`"" -f $Api, $log) -WorkingDirectory $Api -WindowStyle Minimized
        Write-Host "   compilando y arrancando (puede tardar 1-2 minutos)..."
        if (Esperar { ApiLista } 240) { Ok "API respondiendo en http://localhost:8080" } else { Falla "La API no respondio. Revisar $log"; exit 1 }
    }

    Paso "3/4 Emulador Android ($Avd)"
    $dev = (& $Adb devices) -match "emulator-\d+\s+device"
    if ($dev) { Ok "emulador ya encendido" }
    else {
        Start-Process "$Sdk\emulator\emulator.exe" -ArgumentList "-avd",$Avd -WindowStyle Minimized
        & $Adb wait-for-device | Out-Null
        if (Esperar { (& $Adb shell getprop sys.boot_completed 2>$null) -match "1" } 180) { Ok "emulador listo" } else { Falla "El emulador no termino de arrancar"; exit 1 }
    }

    Paso "4/4 Instalando y abriendo el APK firmado"
    $r = & $Adb install -r $Apk 2>&1 | Out-String
    if ($r -match "INSTALL_FAILED_UPDATE_INCOMPATIBLE") { & $Adb uninstall $Pkg | Out-Null; $r = & $Adb install $Apk 2>&1 | Out-String }
    if ($r -match "Success") { Ok "APK instalado" } else { Falla $r; exit 1 }
    & $Adb shell monkey -p $Pkg -c android.intent.category.LAUNCHER 1 | Out-Null
    Start-Process "http://localhost:8080/api/catalogos"
    Start-Process "http://localhost:8080/api/clientes"
    Write-Host "`nTODO LISTO. Usuario de prueba para entrar: daniel / 1234" -ForegroundColor Green
}
"pruebas" {
    Paso "Pruebas unitarias de la app (Kotest + MockK)"
    Push-Location $Raiz
    $lg = Join-Path $env:TEMP "th-test-app.log"; cmd /c "`"$Raiz\gradlew.bat`" cleanTestDebugUnitTest :app:testDebugUnitTest --console=plain > `"$lg`" 2>&1"; Get-Content $lg | Select-Object -Last 4
    $a = Contar "$Raiz\app\build\test-results\testDebugUnitTest"
    Pop-Location
    Paso "Pruebas unitarias del microservicio (MockMvc + H2)"
    Push-Location $Api
    $lg = Join-Path $env:TEMP "th-test-api.log"; cmd /c "`"$Api\gradlew.bat`" cleanTest test --console=plain > `"$lg`" 2>&1"; Get-Content $lg | Select-Object -Last 4
    $b = Contar "$Api\build\test-results\test"
    Pop-Location
    Paso "Resumen"
    if ($a[1] -eq 0) { Ok "App: $($a[0]) pruebas, 0 fallos" } else { Falla "App: $($a[1]) fallos de $($a[0])" }
    if ($b[1] -eq 0) { Ok "Microservicio: $($b[0]) pruebas, 0 fallos" } else { Falla "Microservicio: $($b[1]) fallos de $($b[0])" }
}
"apk" {
    Paso "Verificacion del APK firmado"
    $apksigner = Get-ChildItem "$Sdk\build-tools\*\apksigner.bat" | Sort-Object FullName | Select-Object -Last 1
    Write-Host "   Archivo: $Apk  ($([math]::Round((Get-Item $Apk).Length/1MB,1)) MB)"
    & $apksigner.FullName verify --verbose --print-certs $Apk 2>&1 | Select-String "Verifies|Verified using|certificate DN|SHA-256 digest|signers"
    Write-Host "`n   Configuracion de firma en el codigo: app\build.gradle.kts (signingConfigs), almacen keystore\tratohecho.jks"
}
"detener" {
    Paso "Apagando todo"
    & $Adb emu kill 2>$null | Out-Null
    foreach ($p in 8080, 3306) {
        $c = Get-NetTCPConnection -LocalPort $p -State Listen -ErrorAction SilentlyContinue | Select-Object -First 1
        if ($c) { Stop-Process -Id $c.OwningProcess -Force -ErrorAction SilentlyContinue; Ok "cerrado puerto $p" }
    }
    Start-Sleep 3
    Get-Process emulator, qemu-system-x86_64 -ErrorAction SilentlyContinue | Stop-Process -Force -ErrorAction SilentlyContinue
    & $Adb kill-server 2>$null | Out-Null
    Ok "emulador y adb cerrados"
}
}
