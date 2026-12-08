# `mobile/`

Flutter Android client. **Not scaffolded yet** — `flutter create` was attempted from
the agent shell and hung; it must be run from the user's own PowerShell:

```powershell
cd C:\PulseCheck\mobile
flutter create --no-pub --org com.pulsecheck --project-name pulsecheck --platforms android .
```

After scaffolding, the layout and networking rules to implement are in
`docs/architecture.md` §4.3 (token storage) and §6 (emulator vs device base URL),
and the work items are Stage 3 in `docs/roadmap.md`.
