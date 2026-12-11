# Security policy

## Reporting a vulnerability

Report vulnerabilities privately through GitHub's private vulnerability reporting: open the [Security tab](https://github.com/lemnicloud/wkhtmltopdf-freebsd-build/security) of this repository and choose **Report a vulnerability**. Do not open a public issue, pull request or discussion for a suspected vulnerability.

Include the affected version or commit, what the issue allows, and steps to reproduce it if you can.

We will acknowledge the report and keep you informed while we work on a fix. Please give us reasonable time to release a fix before disclosing the issue publicly. There is no bug bounty program.

## Scope

This policy covers what this repository adds: the `Containerfile`, the release workflow, and problems that exist only in the archives it publishes.

wkhtmltopdf is no longer maintained and its [upstream repository](https://github.com/wkhtmltopdf/wkhtmltopdf) is archived, so vulnerabilities in wkhtmltopdf or its bundled Qt WebKit are not expected to be fixed. This repository does not patch them. Render only HTML you trust, and do not let it fetch content from untrusted sources.
