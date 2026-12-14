Set-PSReadLineOption -PredictionSource History -PredictionViewStyle InlineView

$OneDrive = "$env:UserProfile\OneDrive"
mkdir $OneDrive -ErrorAction Ignore

#TODO: renamed from $git
$src = "C:\src"
mkdir $src -ErrorAction Ignore

#TODO: renamed from $backupDir
$backupNoSync = "C:\backup-no-sync"
mkdir $backupNoSync -ErrorAction Ignore

$tmp = "C:\tmp"
mkdir $tmp -ErrorAction Ignore

#TODO: need to understand this better
$tmpToDelete = "$tmp\ToDelete\$(Get-Date -Format "yyyyMM")"

$transcripts = "$backupNoSync\PowerShell Transcripts"
mkdir $transcripts -ErrorAction Ignore

$InformationPreference = 'Continue'

function setLocationToSrc() {
  if (($Pwd -like '*system32*') -or ($Pwd -like '*danny*')) {
    Set-Location $src
  }
}
setLocationToSrc

function applyTheme() {
  oh-my-posh init pwsh --config c:\src\machine-configs\powershell\ben.omp.json | Invoke-Expression
}

if ($PSVersionTable.PSVersion.Major -gt 5) {
  applyTheme
}

Set-Alias -Name tf -Value tofu.exe
Set-Alias -Name android -Value scrcpy
Set-Alias -Name rm -Value RmOverride
function golden-hammer { claude --permission-mode auto @args }

# TODO: Run this as nightly job
function clear-clipboard {
  Restart-Service -Name "cbdhsvc*" -force
}

function clone-repo($repositoryOrganization, $repositoryName) {
  if (![System.IO.File]::Exists("$src\$repositoryName")) {
    git clone "https://github.com/$repositoryOrganization/$repositoryName.git"
  }
}

function update-default-branches() {
  $repos = Get-ChildItem $src -Directory | Where-Object { Test-Path "$($_.FullName)\.git" -PathType Container }
  $done = [System.Collections.Concurrent.ConcurrentBag[int]]::new()
  $failures = $repos | ForEach-Object -Parallel {
    $path = $_.FullName
    $originHead = git -C $path symbolic-ref --short refs/remotes/origin/HEAD 2>$null
    if (-not $originHead) {
      git -C $path remote set-head origin -a 2>&1 | Out-Null
      $originHead = git -C $path symbolic-ref --short refs/remotes/origin/HEAD 2>$null
    }

    $reason = $null
    if (-not $originHead) {
      $reason = "no origin/HEAD"
    }
    else {
      $branch = $originHead -replace '^origin/', ''
      if ((git -C $path branch --show-current) -eq $branch) {
        if (git -C $path status --porcelain) {
          $reason = "$branch checked out with uncommitted changes"
        }
        else {
          $output = git -C $path fetch origin $branch 2>&1
          if (-not $LASTEXITCODE) { $output = git -C $path merge --ff-only "refs/remotes/origin/$branch" 2>&1 }
          if ($LASTEXITCODE) { $reason = ($output | Select-Object -Last 1) }
        }
      }
      else {
        $output = git -C $path fetch origin "${branch}:${branch}" 2>&1
        if ($LASTEXITCODE) { $reason = ($output | Select-Object -Last 1) }
      }
    }

    if ($reason) {
      [pscustomobject]@{ Repo = $_.Name; Reason = $reason }
    }
    ($using:done).Add(1)
    Write-Progress -Activity "Updating default branches" -Status $_.Name -PercentComplete (($using:done).Count / ($using:repos).Count * 100)
  } -ThrottleLimit 32
  Write-Progress -Activity "Updating default branches" -Completed

  Write-Host "Updated $($repos.Count - @($failures).Count) of $($repos.Count) repositories" -ForegroundColor Green
  if ($failures) {
    Write-Host "Not updated:" -ForegroundColor Yellow
    $failures | Sort-Object Repo | ForEach-Object { Write-Host "  $($_.Repo): $($_.Reason)" }
  }
}

#First Time Setup: https://jobnimbus.atlassian.net/wiki/spaces/DEV/pages/2054684772/Setup+AWS+CLI
#OPTIONS: aws configure list-profiles
function setAwsProfile($awsProfile) {
  aws s3 ls --profile $awsProfile
  setAwsEnv $awsProfile
}
function loginAws($awsProfile) {
  aws sso login --profile $awsProfile
  setAwsEnv $awsProfile
  setTerraformEnv_DevHardCoded
}
function setAwsEnv($awsProfile) {
  $env:AWS_PROFILE = $awsProfile
  Write-Host "AWS_PROFILE set to: $env:AWS_PROFILE"
  $env:AWS_REGION = (aws configure get region --profile $env:AWS_PROFILE)
  Write-Host "AWS_REGION set to: $env:AWS_REGION"
}
function setTerraformEnv_DevHardCoded() {
  if ($env:AWS_PROFILE -eq "dev-terraform") {
    $env:TF_CLI_CONFIG_FILE="~/.terraformrc"
    Write-Host "TF_CLI_CONFIG_FILE set to: $env:TF_CLI_CONFIG_FILE"

    $env:TF_VAR_aws_account_name="dev"
    Write-Host "TF_VAR_aws_account_name set to: $env:TF_VAR_aws_account_name"
    $env:TF_VAR_env="dev"
    Write-Host "TF_VAR_env set to: $env:TF_VAR_env"
    $env:TF_VAR_runtime_config="dev"
    Write-Host "TF_VAR_runtime_config set to: $env:TF_VAR_runtime_config"
    $env:TF_VAR_dd_app_key="null"
    Write-Host "TF_VAR_dd_app_key set to: $env:TF_VAR_dd_app_key"
    $env:TF_VAR_dd_api_key="null"
    Write-Host "TF_VAR_dd_api_key set to: $env:TF_VAR_dd_api_key"
  }
}
function generateLocalEnv() {
  Write-Host "AWS_PROFILE set to: $env:AWS_PROFILE"
  Write-Host "AWS_REGION set to: $env:AWS_REGION"
  
  # To find something aws ecs list-task-definitions | select-string "the thing"
  # To find something aws lambda list-functions | select-string "FunctionName"
  runJnLocalTaskDef "webapp-api2-dev" "$src\dotnet-monolith\API\.env"
  runJnLocalTaskDef "webapp-worker-dev" "$src\dotnet-monolith\Worker\.env"
  runJnLocalTaskDef "jncore-nodeapi-dev" "$src\jncore-monolith\api\.env"
  runJnLocalTaskDef "custom-fields-api-dev" "$src\custom-fields-backend\api\.env"
  runJnLocalTaskDef "activities-api" "$src\activities\api\.env"
  runJnLocalTaskDef "record-authorizer-api" "$src\record-authorizer\api\.env"

  runJnLocalLambdaName "custom-fields-jobs-custom-fields-sync-dev" "$src\custom-fields-backend\lambdas\.env" 
}

function runJnLocalTaskDef($taskDef, $outputFilePath) {
  $overridePath = "$HOME\JobNimbus\local-overrides.json"
  jnlocal dotenv --source taskdef $taskDef -o $outputFilePath -w $overridePath
  Write-Host "Secrets stored for $taskDef in $outputFilePath"
}
function runJnLocalLambdaName($lambdaName, $outputFilePath) {
  $overridePath = "$HOME\JobNimbus\local-overrides.json"
  jnlocal dotenv --source lambda $lambdaName -o $outputFilePath -w $overridePath
  Write-Host "Secrets stored for $lambdaName in $outputFilePath"
}

function createBranch($ticketNumber, $branchName) {
  git cob "danny/${ticketNumber}_${branchName}"
}

function test-jncore(){
  $env:env = "dev"
  yarn mocha --ui bdd -R spec -t 5000 '{,!(node_modules)/**}/*.spec.js'
}

function customFieldsPasswordDev(){
  $DBPORT="5432"
  $DB_USERNAME="phoenix"
  $DBNAME="app_db"
  $RDSHOST="custom-fields-dev-db.ce0vwjvstvmb.us-west-2.rds.amazonaws.com"
  echo "$(aws rds generate-db-auth-token --hostname $RDSHOST --port $DBPORT --username $DB_USERNAME)"
}

function customFieldsPasswordProd(){
  $DBPORT="5432"
  $DB_USERNAME="phoenix"
  $DBNAME="app_db"
  $RDSHOST="custom-fields-prod-db.cj67xhhcbjuh.us-east-1.rds.amazonaws.com"
  echo "$(aws rds generate-db-auth-token --hostname $RDSHOST --port $DBPORT --username $DB_USERNAME)"
}

function RmOverride() {
  param (
    [switch]$rf,
    [string]$path
  )
    Write-Host "rf: $rf"
    Write-Host "Path: $path"

  if (Test-Path $path) {
    if ($rf) {
      Remove-Item -Path $path -Recurse -Force
    } else {
      Remove-Item -Path $path
    }
  } else {
    Write-Host "Path does not exist: $path"
  }
}
