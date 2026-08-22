<#
PowerShell helper to deploy groceryHut_13 WAR to Payara domain1.

Usage examples (run in elevated PowerShell if needed):
.
# Example (MySQL):
.
$PayaraHome = 'C:\Payara_server1'
$WarPath = 'D:\javaee_book\13_Grocery-Hut\13_Grocery-Hut\groceryHut_13\target\groceryHut_13-1.0-SNAPSHOT.war'
$DriverJar = 'C:\Users\you\Downloads\mysql-connector-java-8.0.33.jar' # optional, leave empty if already in domain lib
$DBType = 'mysql'
$DBUser = 'DB_USER'
$DBPass = 'DB_PASS'
$DBHost = 'localhost'
$DBPort = '3306'
$DBName = 'your_db'
$PoolName = 'GroceryHutPool'
$JndiName = 'jdbc/groceryHut'

Run:
powershell -ExecutionPolicy Bypass -File .\scripts\deploy_payara.ps1 -PayaraHome $PayaraHome -WarPath $WarPath -DriverJar $DriverJar -DBType $DBType -DBUser $DBUser -DBPass $DBPass -DBHost $DBHost -DBPort $DBPort -DBName $DBName -PoolName $PoolName -JndiName $JndiName

Notes:
- This script does NOT run on the assistant's machine. Run it locally on your PC where Payara is installed.
- Adjust DBType (mysql|postgres) to change datasource classname and URL template.
- The script quotes the --property value for asadmin to avoid the "Invalid property syntax" error.
#>

param(
    [string]$PayaraHome = 'C:\Payara_server1',
    [string]$WarPath = 'D:\javaee_book\13_Grocery-Hut\13_Grocery-Hut\groceryHut_13\target\groceryHut_13-1.0-SNAPSHOT.war',
    [string]$DriverJar = '',
    [ValidateSet('mysql','postgres')][string]$DBType = 'mysql',
    [string]$DBUser = 'DB_USER',
    [string]$DBPass = 'DB_PASS',
    [string]$DBHost = 'localhost',
    [string]$DBPort = '',
    [string]$DBName = 'your_db',
    [string]$PoolName = 'GroceryHutPool',
    [string]$JndiName = 'jdbc/groceryHut'
)

function Join-PathSafe([string]$a, [string]$b){ return (Join-Path -Path $a -ChildPath $b) }

$Asadmin = Join-PathSafe $PayaraHome 'glassfish\bin\asadmin.bat'
$DomainLib = Join-PathSafe $PayaraHome 'glassfish\domains\domain1\lib'
$Autodeploy = Join-PathSafe $PayaraHome 'glassfish\domains\domain1\autodeploy'
$ServerLog = Join-PathSafe $PayaraHome 'glassfish\domains\domain1\logs\server.log'

Write-Host "Using Payara home: $PayaraHome"
Write-Host "Asadmin: $Asadmin"
Write-Host "WAR: $WarPath"

if (-not (Test-Path $Asadmin)){
    Write-Error "asadmin not found at $Asadmin. Update -PayaraHome to the correct Payara installation path."
    exit 2
}

if (-not (Test-Path $WarPath)){
    Write-Error "WAR file not found at $WarPath"
    exit 3
}

# Optionally copy JDBC driver
if ($DriverJar -and (Test-Path $DriverJar)){
    Write-Host "Copying driver $DriverJar to domain lib..."
    Copy-Item -Path $DriverJar -Destination $DomainLib -Force
    Write-Host "Driver copied."
} elseif ($DriverJar){
    Write-Warning "Driver JAR path given but file not found: $DriverJar. Continuing — ensure JDBC driver is available to Payara."
} else {
    Write-Host "No DriverJar provided. Assuming driver already available to Payara."
}

# Restart domain to pick up driver if we copied one
Write-Host "Restarting domain1 (stop/start)..."
& $Asadmin stop-domain domain1 | Out-Null
Start-Sleep -Seconds 2
& $Asadmin start-domain domain1 | Out-Null
Start-Sleep -Seconds 3
Write-Host "Domain restarted."

# Prepare datasource classname and URL
switch ($DBType){
    'mysql' {
        $DatasourceClass = 'com.mysql.cj.jdbc.MysqlDataSource'
        if (-not $DBPort){ $DBPort = '3306' }
        $Url = "jdbc:mysql://$DBHost`:$DBPort/$DBName"
    }
    'postgres' {
        $DatasourceClass = 'org.postgresql.ds.PGSimpleDataSource'
        if (-not $DBPort){ $DBPort = '5432' }
        $Url = "jdbc:postgresql://$DBHost`:$DBPort/$DBName"
    }
}

$PropertyValue = "user=$DBUser:password=$DBPass:URL=$Url"
Write-Host "Creating JDBC connection pool $PoolName with datasource class $DatasourceClass"

# Create pool (quote property value)
$createPoolCmd = "create-jdbc-connection-pool --datasourceclassname \"$DatasourceClass\" --restype \"javax.sql.DataSource\" --property \"$PropertyValue\" $PoolName"
Write-Host "Running: asadmin $createPoolCmd"
& $Asadmin $createPoolCmd 2>&1 | Tee-Object -Variable poolOutput

if ($LASTEXITCODE -ne 0){
    Write-Warning "create-jdbc-connection-pool returned non-zero exit code. Output:"
    $poolOutput | ForEach-Object { Write-Host $_ }
    Write-Host "You may need to inspect the output above; continuing to attempt to create resource may fail."
}

# Create JDBC resource bound to JNDI name
$createResCmd = "create-jdbc-resource --connectionpoolid $PoolName $JndiName"
Write-Host "Running: asadmin $createResCmd"
& $Asadmin $createResCmd 2>&1 | Tee-Object -Variable resOutput

if ($LASTEXITCODE -ne 0){
    Write-Warning "create-jdbc-resource returned non-zero exit code. Output:"
    $resOutput | ForEach-Object { Write-Host $_ }
}

# Deploy WAR (force redeploy)
$deployCmd = "deploy --force=true \"$WarPath\""
Write-Host "Deploying WAR: asadmin $deployCmd"
& $Asadmin $deployCmd 2>&1 | Tee-Object -Variable deployOutput

if ($LASTEXITCODE -ne 0){
    Write-Error "Deployment failed. Output:"
    $deployOutput | ForEach-Object { Write-Host $_ }
    Write-Host "Tail of server.log (last 100 lines):"
    if (Test-Path $ServerLog){ Get-Content $ServerLog -Tail 100 }
    exit 4
} else {
    Write-Host "Deployment command completed. Output:"
    $deployOutput | ForEach-Object { Write-Host $_ }
}

Write-Host "Showing last 200 lines of server.log to verify startup/errors:"
if (Test-Path $ServerLog){ Get-Content $ServerLog -Tail 200 } else { Write-Warning "server.log not found at $ServerLog" }

Write-Host "Done. If there are errors in the log about jdbc/groceryHut or driver ClassNotFoundException, please paste the tail here and I will help further."
