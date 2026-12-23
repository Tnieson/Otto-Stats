# OttoTracker

A native, offline-first baby care tracker for iPhone.

## Current foundation
- SwiftUI interface with dashboard, quick logging, and activity history
- SwiftData local persistence (no account or network required)
- Feeding, diaper, and sleep entries
- Single GitHub Actions workflow that builds an unsigned iOS IPA for sideloading

## Build
The GitHub Actions workflow runs on a standard macOS hosted runner and uploads the IPA as an artifact. The repository is public, so standard hosted runner usage is free under GitHub's current policy.

## Roadmap
Growth, health and medication tracking, milestones, reminders, export, multi-baby profiles, and optional caregiver sync will be added in later iterations.