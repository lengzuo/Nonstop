# Changelog

All notable changes to Nonstop are documented here.

---

## [0.1.0] – Unreleased

### Changed
- Continue Watching hides a video that you did not watch for 30 days. It stays in History and still resumes where you stopped
- Version numbering restarts at 0.1.0

### Removed
- Firebase Analytics and Crashlytics, with the "Disable Analytics & Crash Reporting" and "Send Diagnostic Report" settings

### Fixed
- A video could start at the beginning and lose its saved position when it played from a fallback source, or when another video was opened while it loaded
