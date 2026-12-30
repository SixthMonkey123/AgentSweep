PineJetty 1.3 · PJ-1.2 · TidyDock Lab

The proprietary license and monitor registration/scheduling module ships as binaries only.
Use the supplied arm64 macOS or x64 Windows binary with the matching client.
The client validates the packaged binary before loading it. See LicenseNotices.txt for third-party terms.

The local pj_schedule_v1 interface accepts a UTF-8 JSON request containing a credential and an ordered list of monitor IDs and optional user folders. It returns the license status, usage, admitted monitors and paused items. No network access is needed. The module does not scan or delete files.
