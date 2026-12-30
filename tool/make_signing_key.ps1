# Makes the key that signs Android releases, and helps save it in GitHub.
#
# Run it once, on your own computer. The key and its password are written to a
# folder there and copied to your clipboard. They are never sent anywhere.
param(
  [string]$Folder = (Join-Path $HOME 'Wheels of Steel signing key'),
  [switch]$NoPrompt  # Only make the files. Used to test this script.
)

& {
  $ErrorActionPreference = 'Stop'
  $keyFile = Join-Path $Folder 'release.pfx'
  $passwordFile = Join-Path $Folder 'password.txt'

  if (Test-Path $keyFile) {
    # Never replace a key: apps signed with it could no longer be updated.
    Write-Host 'You already have a key, so nothing was changed. Using this one:' -ForegroundColor Yellow
    Write-Host "  $Folder"
  } else {
    New-Item -ItemType Directory -Force $Folder | Out-Null
    $bytes = New-Object byte[] 30
    $random = [Security.Cryptography.RandomNumberGenerator]::Create()
    $random.GetBytes($bytes)
    $password = [Convert]::ToBase64String($bytes) -replace '[^A-Za-z0-9]', 'x'
    $made = New-SelfSignedCertificate -Type Custom -Subject 'CN=Wheels of Steel' `
      -FriendlyName 'release' -KeyAlgorithm RSA -KeyLength 2048 -HashAlgorithm SHA256 `
      -KeyUsage DigitalSignature -KeyExportPolicy Exportable `
      -NotAfter (Get-Date).AddYears(40) -CertStoreLocation 'Cert:\CurrentUser\My'
    try {
      $secure = ConvertTo-SecureString $password -AsPlainText -Force
      Export-PfxCertificate -Cert $made -FilePath $keyFile -Password $secure | Out-Null
      [IO.File]::WriteAllText($passwordFile, $password)
    } finally {
      # The files are the only copy; don't leave another in Windows.
      Remove-Item "Cert:\CurrentUser\My\$($made.Thumbprint)" -DeleteKey
    }
    Write-Host 'Your signing key is ready:' -ForegroundColor Green
    Write-Host "  $Folder"
  }
  if ($NoPrompt) { return }

  $page = 'https://github.com/aranya-chatterjee/WOS-WHEELS-OF-STEEL/settings/secrets/actions/new'
  $secrets = @(
    @('ANDROID_KEYSTORE_BASE64', [Convert]::ToBase64String([IO.File]::ReadAllBytes($keyFile))),
    @('ANDROID_KEYSTORE_PASSWORD', [IO.File]::ReadAllText($passwordFile))
  )
  $step = 0
  foreach ($secret in $secrets) {
    $step++
    Write-Host ''
    Write-Host "Secret $step of 2" -ForegroundColor Cyan
    Read-Host 'Press Enter to open GitHub (sign in if it asks)' | Out-Null
    Start-Process $page
    Set-Clipboard $secret[1]
    Write-Host "  Name:    $($secret[0])"
    Write-Host '  Secret:  already copied. Click the Secret box and press Ctrl+V'
    Write-Host '  Then click Add secret.'
    Read-Host 'Press Enter here when you have done that' | Out-Null
  }
  Set-Clipboard ' '
  Write-Host ''
  Write-Host 'Done. Last step: back up this folder somewhere safe.' -ForegroundColor Green
  Write-Host '  Without it you can never update the app for people who have it.'
  Write-Host '  Never share it or put it on GitHub.'
  Start-Process explorer $Folder
}
