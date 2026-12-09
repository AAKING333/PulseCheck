# PulseCheck Mobile — UI/UX Design Specification

**Status:** v1 (Stage 3 — Auth slice)  
**Platform:** Flutter / Android (dark mode only for MVP)  
**Design direction:** Dark, high-density, professional developer/sysadmin monitoring console (inspired by Linear, Vercel dashboard hierarchy, and modern infrastructure monitoring tools).

This document is the visual contract for the mobile client. New screens must reuse these tokens and components before inventing new ones.

---

## 1. Design Philosophy

- **Operational clarity over decoration.** Every pixel should help a user answer: “Is it up? What broke? When?”
- **Dense but readable.** Information-rich layouts with disciplined spacing — no wasted hero areas, no marketing fluff.
- **Calm dark UI, loud status.** The interface stays neutral; semantic status colors carry the signal.
- **Trustworthy & precise.** Monospaced metrics, explicit timestamps, visible states (loading/empty/error/offline) — never ambiguous.
- **Native-feeling, brand-consistent.** Material 3 mechanics, PulseCheck visual language.

---

## 2. Color System (Semantic Tokens)

Dark mode only. Do not introduce ad-hoc hex values in widgets; use `AppColors`.

### 2.1 Surfaces & Structure

| Token | Hex | Usage |
|---|---|---|
| `bg` | `#0B0F17` | App scaffold / page background (deep slate) |
| `surface` | `#141A25` | Cards, panels, sheets, input fills |
| `surfaceAlt` | `#1E2638` | Elevated/hovered surface, selected rows, secondary containers |
| `border` | `#2A3447` | 1px borders, dividers, input outlines |
| `borderStrong` | `#3A4761` | Focused/active border (non-brand) |

### 2.2 Brand / Accent

| Token | Hex | Usage |
|---|---|---|
| `accent` | `#00F0FF` | Primary brand accent, focus ring, key highlights |
| `accentActive` | `#00D8E6` | Pressed/active accent |
| `accentMuted` | `#00F0FF` @ 12% | Subtle accent tint backgrounds |
| `onAccent` | `#0B0F17` | Text/icon on accent-filled buttons |

### 2.3 Status Semantics (meaning is fixed)

| Token | Hex | Usage |
|---|---|---|
| `success` | `#10B981` | Healthy / UP / resolved |
| `warning` | `#F59E0B` | Degradation / slow / caution |
| `danger` | `#EF4444` | Downtime / DOWN / critical / destructive |
| `paused` | `#6B7280` | Paused / disabled / unknown-neutral |
| `info` | `#38BDF8` | Informational (sparingly) |

Each status color has a `*Muted` background variant at ~12% opacity for pills/badges.

### 2.4 Text

| Token | Hex | Usage |
|---|---|---|
| `textPrimary` | `#F9FAFB` | Primary content, headings, values |
| `textSecondary` | `#9CA3AF` | Supporting labels, descriptions |
| `textMuted` | `#6B7280` | Placeholders, disabled, tertiary meta |

### 2.5 Accessibility / contrast notes
- Primary text on `bg`/`surface` must remain comfortably readable (near-white on deep slate).
- Never use accent cyan as body text on dark surfaces except for small, intentional interactive labels; prefer `textPrimary` for content.
- Status is never communicated by color alone — always pair with a label/icon.

---

## 3. Typography

**Primary UI font:** Inter (via `google_fonts`).  
**Metric/status font:** JetBrains Mono (or Roboto Mono fallback) for status codes, latencies, timestamps, and small machine-readable values.

### 3.1 Scale

| Style | Size / Line height | Weight | Usage |
|---|---:|---:|---|
| `display` | 24 / 32 | 700 | Screen titles (“PulseCheck”, section hero) |
| `title` | 18 / 26 | 600 | Card titles, section headers |
| `body` | 14 / 20 | 400 | Default body, form text |
| `bodyStrong` | 14 / 20 | 600 | Emphasized body, button labels |
| `caption` | 12 / 16 | 400 | Helper text, metadata |
| `microMono` | 10 / 14 | 500 | Status pills, latency, codes, timestamps (monospace) |

Rules:
- No oversized marketing type. No more than one `display` per screen.
- Letter spacing: default for Inter; `microMono` slightly widened (+0.2) for legibility.
- Numeric/metric values use tabular/monospace styling where practical.

---

## 4. Spacing & Layout

**Base grid:** 4px.

| Token | Value | Common use |
|---:|---:|---|
| `xs` | 4 | Tight icon gaps |
| `sm` | 8 | Related element gap |
| `md` | 12 | Compact padding |
| `lg` | 16 | Default padding / gaps |
| `xl` | 24 | Section spacing |
| `xxl` | 32 | Screen vertical rhythm |
| `xxxl` | 48 | Major section break / top breathing room |

Layout rules:
- Screen horizontal padding: 20px (content) with 24px top section spacing.
- Lists/cards: 12px vertical gap; internal card padding 16px.
- Touch targets minimum 44px height.

---

## 5. Components & Elevation

- **Corners:** 8px radius for cards/inputs/buttons; 6px for small chips.
- **Borders:** 1px solid `border` (`#2A3447`) on cards and inputs. No heavy drop shadows.
- **Elevation:** flat by default. Depth is communicated via surface color steps + border, not shadow.
- **Buttons:** primary = solid accent fill with `onAccent` text; secondary = transparent/surface with border; destructive = danger-tinted. Height 48, radius 8.
- **Inputs:** filled (`surface`), 1px border, 8px radius; focus border = `accent` (`#00F0FF`) with subtle accent glow (shadow/border only, no layout shift). Error = `danger` border + caption.
- **Cards:** `surface` background, 1px `border`, 8px radius, 16px padding.
- **Status pill:** small rounded badge, muted status background + solid status text, monospaced micro label (e.g., `UP`, `DOWN`, `PAUSED`).
- **Icons:** Lucide (or Material) line icons, 18–20px, stroke-consistent. **No emojis as UI icons.**

---

## 6. Motion

- Subtle, functional only: 150–200ms ease-out for state changes, focus, button press.
- No decorative looping animations. Loading uses a restrained progress indicator in accent.

---

## 7. Anti-Patterns (explicitly forbidden)

- Generic purple/blue “AI gradient” backgrounds or gradient-filled cards.
- Glassmorphism / heavy blur as a default surface treatment.
- Excessive pill/chip buttons for primary actions.
- Heavy drop shadows, neumorphism.
- Emoji used as icons.
- Unpadded dense lists; cramped forms with no vertical rhythm.
- Color-only status (no label).
- Random one-off colors/spacing outside tokens.

---

## 8. Stage 3 Auth Screen Notes

**Login / Register**
- Background: `bg` (`#0B0F17`). Centered content column, max width constrained.
- Brand mark/title block: “PulseCheck” wordmark + short operational subtitle; accent used sparingly (dot/underline/icon).
- Form card: `surface` + 1px `border`, 8px radius, 16–24px padding.
- Fields: email + password (confirm password on register), clear labels, focus ring in `accent`.
- Primary action: full-width accent button (“Sign in” / “Create account”).
- Secondary action: text/link to switch auth mode.
- Error feedback: inline banner (danger-muted bg, danger border/text) above actions; no disruptive modal for validation/auth errors.
- Loading: button shows progress + disables duplicate submit.

This is the only UI scope for the current pass (no target list / monitoring detail screens yet).
