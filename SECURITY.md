# Security policy

## Supported versions

Security fixes are made for the latest minor release. Older releases don't
receive fixes; update to the latest version.

| Version | Supported |
| --- | --- |
| 0.4.x | Yes |
| < 0.4 | No |

## Reporting a vulnerability

Please don't report security problems in public issues, discussions or pull
requests. Report them privately with GitHub's
[private vulnerability reporting](https://github.com/ThorFuchs/Swift-KaTeX/security/advisories/new).

Include:

- the affected version and platform (macOS, iOS or visionOS version);
- the TeX source, options or calls that trigger the problem;
- what happens and what you expected, and the impact you see.

You'll get an acknowledgement within 7 days. Once the problem is confirmed, a
fix is prepared privately and released, and the advisory is published with
credit to the reporter unless you prefer otherwise.

## Scope

In scope: this package's Swift code, `render.js` and `render.html`, and how
they use WebKit and JavaScriptCore. The package treats TeX as untrusted data;
see the [security guide](Sources/KaTeX/KaTeX.docc/SecurityAndLimits.md) for the
safeguards and their documented limits. A denial of service that stays within
those documented limits (for example a slow formula under the source-length
and `maxExpand` bounds) isn't a vulnerability.

Problems in KaTeX itself belong upstream: see
[KaTeX's security policy](https://github.com/KaTeX/KaTeX/security/policy). If
you aren't sure where a problem belongs, report it here.
