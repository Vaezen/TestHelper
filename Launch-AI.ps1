# cspell:words Ollama BSTR
# Launch a separate PoB AI Edition session. No administrator privileges needed.
$ErrorActionPreference = 'Stop'
$root = $PSScriptRoot
$exe = Join-Path $root 'runtime\Path{space}of{space}Building.exe'
if (-not (Test-Path -LiteralPath $exe)) { throw 'PoB runtime missing. Extract the complete GitHub branch ZIP first.' }
$python = Get-Command py -ErrorAction SilentlyContinue
$pythonArgs = @('-3')
if (-not $python) {
    $python = Get-Command python -ErrorAction SilentlyContinue
    $pythonArgs = @()
}
if (-not $python) { throw 'Install Python 3.10 or newer from python.org and reopen this launcher.' }
$version = & $python.Source @pythonArgs -c "import sys; print(int(sys.version_info >= (3,10)))"
if ($version -ne '1') { throw 'Python 3.10 or newer is required.' }

Write-Host 'Path of Building AI Edition' -ForegroundColor Cyan
Write-Host '1. OpenAI API (usage charges apply)'
Write-Host '2. Local Ollama (must already be running)'
Write-Host '3. Offline smoke test (no model or API key)'
$choice = Read-Host 'Choose provider [1/2/3]'
if ($choice -eq '1') {
    $env:POB_AI_URL = 'https://api.openai.com/v1/chat/completions'
    $model = Read-Host 'Model [gpt-4.1-mini]'
    if (-not $model) { $model = 'gpt-4.1-mini' }
    $env:POB_AI_MODEL = $model
    if (-not ($env:POB_AI_API_KEY -or $env:OPENAI_API_KEY)) {
        $secret = Read-Host 'OpenAI API key (not saved)' -AsSecureString
        $ptr = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($secret)
        try { $env:POB_AI_API_KEY = [Runtime.InteropServices.Marshal]::PtrToStringBSTR($ptr) }
        finally { [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($ptr) }
    }
} elseif ($choice -eq '2') {
    $env:POB_AI_URL = 'http://127.0.0.1:11434/v1/chat/completions'
    $env:POB_AI_MODEL = Read-Host 'Installed Ollama model name'
    if (-not $env:POB_AI_MODEL) { throw 'Specify an installed Ollama model.' }
    $env:POB_AI_OFFLINE = '0'
} elseif ($choice -eq '3') {
    $env:POB_AI_OFFLINE = '1'
} else { throw 'Choose 1, 2, or 3.' }

if ($choice -ne '3') { $env:POB_AI_OFFLINE = '0' }
$bridge = Join-Path ([IO.Path]::GetTempPath()) ('pob-ai-' + [Guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $bridge | Out-Null
$env:POB_AI_BRIDGE = $bridge
$server = Join-Path $root 'ai_backend\server.py'
$arguments = @($pythonArgs) + @(('"' + $server + '"'), ('"' + $bridge + '"'))
$backend = $null
try {
    $backend = Start-Process -FilePath $python.Source -ArgumentList $arguments -WorkingDirectory $root -PassThru
    $deadline = (Get-Date).AddSeconds(15)
    while (-not (Test-Path (Join-Path $bridge 'ready'))) {
        if ($backend.HasExited -or (Get-Date) -gt $deadline) { throw 'Backend failed to start.' }
        Start-Sleep -Milliseconds 250
    }
    # The GUI does not need the provider credential.
    Remove-Item Env:POB_AI_API_KEY -ErrorAction SilentlyContinue
    Remove-Item Env:OPENAI_API_KEY -ErrorAction SilentlyContinue
    $pob = Start-Process -FilePath $exe -WorkingDirectory $root -PassThru
    $pob.WaitForExit()
} finally {
    if ($backend -and -not $backend.HasExited) { Stop-Process -Id $backend.Id -ErrorAction SilentlyContinue }
    Remove-Item -LiteralPath $bridge -Recurse -Force -ErrorAction SilentlyContinue
    Remove-Item Env:POB_AI_BRIDGE -ErrorAction SilentlyContinue
    Remove-Item Env:POB_AI_API_KEY -ErrorAction SilentlyContinue
}
