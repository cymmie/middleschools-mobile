# Security
No credential, token, password, API key or signing key is stored in this repository.
Every secret needed by build or release must be a GitHub Secrets variable, referenced in workflows as secrets.NAME and never printed.
Phase 1 debug build needs no secret. Release signing, Firebase, Flutterwave, Wajo and Cloudflare values stay server-side or in GitHub Secrets only.
