# Runs BidLive on Flutter Web with a persistent Chrome profile and fixed port
# so your Firebase login session stays signed in until you click Sign Out.

$profileDir = "$env:LOCALAPPDATA\BidLiveChromeProfile"
New-Item -ItemType Directory -Force -Path $profileDir | Out-Null

flutter run -d chrome --web-port=5050 --web-browser-flag="--user-data-dir=$profileDir"
