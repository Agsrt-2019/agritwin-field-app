# AgriTwin branding audit

| place | status | result or remaining reason |
|---|---|---|
| QML app and cloud login logos | done | App logo resource resolves to the AgriTwin SVG only in AgriTwin builds; cloud login uses the AgriTwin logo. Upstream resources remain for the default build. |
| AgriTwin logo resource bundle | done | Root logo and every SVG under `agritwin/brand/src/` are included only when `AGRITWIN_BUILD` is enabled. |
| Welcome screen website and store review links | done | Website action uses configured `agritwinUrl`; upstream website, news, Play Store, and review actions are disabled for AgriTwin builds. |
| Cloud help, plans, registration terms, storage help, tracking and sensor help | done | Upstream documentation and plan/legal links are removed or inert in AgriTwin builds. Registration remains disabled there. |
| Plugin documentation and changelog sponsor/release links | done | Upstream documentation, sponsor, and release links are unavailable in AgriTwin builds. |
| About screen upstream marks and links | done | Upstream credit sections, documentation, and sponsor controls are hidden in AgriTwin builds. The AgriTwin credit block is unchanged. |
| Android runtime notification mark | done | AgriTwin builds substitute the AgriTwin vector drawable for the runtime notification resource in the generated Android package; the checked-in default drawable is unchanged. |
| Visible QField wording and translated service names | remaining | Handled by the separate translation work; this patch changes links and artwork only. |
| Internal identifiers, settings keys, imports, legal attribution, and implementation comments | remaining | Kept for compatibility and attribution; these are not UI logo or link targets. |
