# Login quota fix build163 checks

- Exact cause: Cloudflare D1 daily operation limit exceeded alert 22:10 Lagos 2026-12-31; Workers 91% 22:22 Lagos. Reset 01:00 Lagos 2027-01-01 (00:00 UTC).
- Zenas correct-password mobile login 00:50 Lagos showed server generic 500 "Something went wrong. Try again."
- Live probe wrong-password nonexistent test email answered 401 in 0.6s, proving endpoint/read path alive and password path not the break; correct login needs D1 writes (session insert uncaught) which quota kills.
- Build162 diff vs build161 touched only call joined guard + markers, not login. Mobile v0.3.53 did not change login request.
- Fix held build163: quota/limit errors answer 503 busy plain message; login skips redundant last_ip DDL check when column present; session insert retries once on transient non-quota failure.
- Tests: tests/login-quota-build163.test.js 4/4 (normal 200+cookie, wrong 401, quota read 503, quota session 503); full backend suite all files pass; node --check clean; zero em dash.
- Zip middleschools-build163.zip 115 files, 6,483,263 bytes, SHA-256 f8aa0dfe979cb03e81da7501aae1c256406ac8fbcd35c087d540de9ed1e12784.
- Not deployed, not phone-proven. After 01:00 reset login should work even before deploy; deploy build163 so next quota hit says busy instead of broken.
- Quota burn itself not solved; structural polling still exhausts D1/Workers daily.
