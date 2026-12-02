# Family Hub — Meal Module Implementation Roadmap (Family + Personal + AI)

**Version:** 3.0 · written 2026-12-02 against the codebase in `android.zip` (files dated up to 2026-11-29; Phases 1–5 are in the tree).
**Replaces:** v2.0 (2026-11-12, `android_2.zip`). v3 re-reads the new archive, corrects what moved, and adds the one thing v2 deliberately deferred: **an AI provider platform** (add / reorder / test / activate / fall back) and **AI-powered meal features** that sit on top of it.
**Where it lives:** save as `docs/MEAL_MODULE_ROADMAP.md`. `docs/ROADMAP.md` stays the product roadmap; this file is the engineering source of truth for Meal (same relationship as `PHASE3_CHORES_ROADMAP.md`).
**Scope:**
1. **Family meal planning**: suggestions safe for every selected member, respecting dislikes (manager-controlled), the family budget and nutrition targets.
2. **Personal meal planning**: suggestions from the member's own private profile.
3. **Meal tracking.**
4. **AI Hub (module-neutral):** family-level AI providers managed by the **admin and the Household Manager**, with ordered fallback, per-provider test, active/inactive, health and limits. Meal is its first consumer; the dormant dashboard "Ask AI" (`FeatureFlags.askAi`) can reuse it later.
5. **Meal AI features:** explanations, natural-language search, week composition, recipe drafts, substitutions, shopping-list tidy: always **validated by the deterministic engine**, never the authority.

All Bangladesh-aware: Bangla/English food names, six seasons, regional availability, BDT affordability.
**Not in scope:** diagnosis or treatment advice, clinical diets, automatic calorie prescriptions, food delivery, price scraping, wearables, photo recognition, any AI that receives private health data.

---

## 0. How to use this file

1. Work in the order of §5 and §9. A step starts only when everything in **Depends** is merged and CI is green. One step = one branch = one commit: `ML-12: Recipe domain`, `AI-05: Provider adapters`.
2. Paste the **implementation prompt** (Appendix C) for each step. The implementing agent (Gemini) lists the files first, implements only that step, reports real command output, then **stops**. Claude reviews the diff and rates it, as in Phases 3–5.
3. `[OWNER]` = a decision only you can make (default given, so work is never blocked). `[VERIFY]` = depends on current Firebase / package / provider / dataset behaviour: check the official source or run it, never assume.
4. The product rules in §3 are **invariants**. A step that would break one stops and asks.
5. Nothing here authorises refactoring existing code, adding packages, changing existing behaviour, or editing `CLAUDE.md`/`AGENTS.md` without your approval. Unavoidable edits to existing files are listed in §1.5 and in the step.
6. To send code for review use `tools/make_upload_zip.ps1` (Appendix E). It never includes `android/key.properties` or `google-services.json`.

---

## 1. What the audit of the repository found

### 1.1 What changed since v2 (read from the new archive)

| v2 said | The new archive says | Effect on this plan |
|---|---|---|
| Rules ≈ 3,260 lines; 15 of 153 rules tests fail | `firestore.rules` is **3,320 lines**. `docs/phase5_contract.md` now reports the combined emulator run at **673 passed / 33 failed**; the occurrence (101), parity (6) and comments (27) suites pass standalone, so the failures are test isolation / budget, not logic. | ML-01 re-baselines; Meal and AI are never blamed for these. |
| (not mentioned) | `firebase/README.md`: **rules publish through the CLI failed with HTTP 409** (firebase-tools#10819, "large rules files"); the owner must paste rules in the console, and Firestore denied every client until that was done (measured 2026-11-08). | **New risk R-11:** every Meal/AI rules block makes the file bigger. Each data step records the rules file size; blocks stay small; publishing is an owner step. |
| Permissions: family / bazar / chores | Phase 4 added `manageEngagement`, `manageDashboardLayout`, `manageNotificationDefaults` in the **family** module; the "Household Manager" is `Role.moderator` and acts as finance manager only while `settings/permissions.moderatorManagesFinance` is on (rules: `financeManager(f)`). | AI uses the same pattern (`manageAiProviders`, `useAi`) so "admin and Household Manager" is already a solved shape. |
| Generic `settings/{s}` rule admin-only | The generic block now carves out `dashboard`, `engagement`, `notificationDelivery`, `notificationDefaults`; `bazar` is writable by `financeManager`. | `settings/meals` and `settings/ai` each need their own carve-out and block (ML-16, AI-04). |
| Home listeners 7 | Measured **13**; `home_listener_census_test.dart` asserts that number. | Meal/AI add **zero** Home listeners (ML-31b). |
| (not mentioned) | `FeatureFlags.askAi` exists and `home_screen.dart:122` shows a dormant widget behind it. | The AI Hub is built module-neutral so Ask AI can reuse it. |
| Packages: no `http`, no secure storage | `pubspec.yaml` now also has `pdf`, `printing`, `share_plus`, `csv`, `fl_chart`, `flutter_timezone`, `firebase_messaging`. Still **no HTTP client package, no secure-storage package**, `assets/` holds only fonts. | AI transport uses `dart:io` `HttpClient` in one file (no new package) unless you approve `http` (ADR 0025). Shopping-list export can reuse `pdf`/`printing`/`share_plus`. |
| CLAUDE.md rules 1–77; ADRs up to 0020 | Unchanged: the last rule is **77**, the last ADR **0020**. | v2 numbering (rules 78+, ADR 0021+) is still free. AI takes rules 88–97 and ADR 0025–0026. |
| v2 cited `UPLOAD_CODEBASE*.md` docs | They are **not in this archive**. | Replaced by `tools/make_upload_zip.ps1` (Appendix E). |
| Zip content | The archive contains `android/key.properties` (signing passwords), `android/.gradle` (80 MB of caches) and `firestore-debug.log`. | The script excludes them. **Rotate the signing passwords if that zip was shared outside your own tools.** |
| Still true | No Meal code, **no AI code, no `functions/` folder, no Study Lamp**. Spark plan. ADR 0020 (push via Cloud Functions on Blaze) still deferred; every notification type runs as *Normal*. | AI runs **directly from the device** on Spark (D-AI-2); a Blaze gateway stays a later transport swap. |

### 1.2 Facts that shape the plan (updated)

| # | Fact (source) | Consequence |
|---|---|---|
| F-1 | Flutter, Riverpod 3 (`flutter_riverpod ^3.4.3`), `go_router ^18`, `cloud_firestore 7.0.0`, no codegen (ADR 0004), Android first. | Hand-written immutable models, `Notifier`/`AsyncNotifier`. No new state/routing library. |
| F-2 | **Spark plan; no Cloud Functions** except the dormant push sender (ADR 0020, rule 74). `FeatureFlags.pushBackend = false`. | No server can hold provider keys. See D-AI-2 and D-AI-5 for the honest consequences. |
| F-3 | No AI code exists (`lib/`, `test/`, `docs/`, `pubspec.yaml` searched). Only `FeatureFlags.askAi = false` and the "draft-then-confirm, same use cases as the UI" principle. | Designed from scratch, keeping that principle. |
| F-4 | `FeatureFlags` are compile-time consts. `ModuleFlags.isEnabled` is **default-on**. | Meal stays unregistered behind `FeatureFlags.meals = false` until the gate (ML-40). AI behind `aiProviders` and `mealAi`. |
| F-5 | `ModuleRegistry.standard()` = `[ChoresModule(), BazarModule()]`; `PermissionModule { family, bazar, chores }`. | Meal = one `FamilyModule` + `PermissionModule.meals`. **AI is not a module**: its permissions live in `family`, like engagement and dashboard layout. |
| F-6 | One permission matrix `permission_policy.dart`; `docs/permission_matrix.md` generated (`UPDATE_PERMISSION_MATRIX=1`); `no_role_checks_in_ui_test`. | New rows + regenerated matrix; the owner ratifies. |
| F-7 | Rules cannot loop over lists; expression budget is scarce; combined run 673/33; CLI publish 409. | Many small `match` blocks, one validator per transition, measured per step (§4.4). |
| F-8 | Owner-only precedents: `families/{f}/memberStats/{uid}` (rule 64) and `users/{uid}/devices`. | Private meal data follows them. |
| F-9 | Money = integer paisa; quantities = integer milli-units; no `double`; dates via `FamilyDateKeys` + `Clock`; ids made once per intent. | Nutrients, prices, portions are fixed-point; unknown ≠ zero. |
| F-10 | Everyday writes = one batch, no server probe, queue offline; administrative/integrity writes need the server (rules 16, 26). | §4.5. AI provider writes and tests are **server-required**. |
| F-11 | `docs/new_collection_checklist.md` applies to every collection. | Every data step carries it. |
| F-12 | Architecture tests: layers, 300-line cap, `no_unbounded_queries`, `no_hardcoded_options`, `no_raw_color`, `no_step_todos`, notification-plugin boundary, ARB parity. `flutter analyze` zero incl. infos. | All Meal/AI code passes them. Food lists and provider presets live in **data assets**. |
| F-13 | Audit events are closed vocabularies in Dart and rules; type + params, never display text. | `meal.*` and `ai.*` types in both places. Params never hold health data, keys or prompts. |
| F-14 | Bazar `Item.lastUnitPrice` (`Money?`), `catalogIndexProvider`, `monthExpensesProvider` are the sanctioned read paths. | Meal cost reads Bazar **only through providers**. |
| F-15 | `normalizeSearch` lives in Bazar's `text_normalizer.dart`. | Importing it couples features; approval needed (ML-09). |
| F-16 | Account deletion soft-deletes `users/{uid}`; subcollections untouched; sign-out wipes the Firestore cache (`CacheWipe`). | Private meal data needs an eraser (ML-36). |
| F-17 | Router is family-gated; a user has one family. | Personal mode requires family membership. |
| F-18 | `FamilySeeder` ≤ 500 writes per batch; `assets/` only fonts. | Catalogue and AI presets are bundled assets (two `pubspec.yaml` asset lines). |
| F-19 | Step cards use Type/Depends/Files/Done-when. | Same style here. |
| F-20 | **Household Manager = `Role.moderator`** with `moderatorManagesFinance` (default on). Rules helpers: `isAdmin`, `isMod`, `isManager`, `financeManager`. | "Admin and Household Manager" = `financeManager(f)` in rules and the same flag in `PermissionPolicy` (D-AI-3). |
| F-21 | `settings/permissions` (admin-only) holds `membersCanInvite`, `choreVerificationEnabled`, … and feeds `PermissionSettings`; rules have `membersMayInvite(f)` as a pattern. | `membersCanUseAi` is added there (D-AI-4). |
| F-22 | Reminders: only `ReminderPlanner`/`ReminderScheduler` (rule 61); three switches by `ReminderPrecedence` (63); push vs normal only by `DeliveryPolicy` (73); generic text (75). | Meal reminders (ML-35) register notification types there; all *Normal* while push is deferred. |
| F-23 | Dashboard visibility/order only by `DashboardResolver` (rule 68); a card never opens a listener. Census 13. | ML-31b. |
| F-24 | Android manifest declares INTERNET (Firebase needs it). No cleartext config reviewed. | AI transport is **https only**, enforced in domain validation and in the transport. |
| F-25 | `lib/core/localization/generated/*` is committed and hand-maintained when no SDK is available (`flutter gen-l10n` must then show no diff). | Every UI step adds ARB keys to both ARBs **and** the three generated files. |
| F-26 | Firestore document reads are **unmeasured** (`docs/QUOTA_AUDIT.md`). | No quota claims; ML-38 measures Meal/AI reads. |
| F-27 | 364 test files in `test/`. | Meal/AI tests mirror `lib/`. |

### 1.3 Reusable components

`FamilyModule`/`ModuleRegistry`, `PermissionPolicy`/`requirePermission`/`PermissionGate`/`ref.can`, `TxRunner`/`guardWrite`/`AuditWriter`/`BaseMapper`, `Result<T>`/`AppFailure`, `Money`/`Quantity`/`parseScaledDecimal`, `DateKey`/`MonthKey`/`FamilyDateKeys`/`Clock`/`IdGenerator`, `AppFormatters`, theme tokens + `StatusChip`/`EmptyState`/`ErrorView`/`MonthSwitcher`/`PersonPicker`/`DaySectionHeader`/`AppAvatar`/`ReasonSheet`, `FeatureFlags`, `ReminderPlanner`/`ReminderScheduler`/`DeliveryPolicy`, `DashboardResolver`, settings-document pattern (`BazarSettings`: absent doc ⇒ defaults), `InMemoryBackend` + `FakeTxRunner`, `SharedPreferences` (local prefs pattern of `calendarPrefsProvider`), `CacheWipe`, the rules-test template `firebase/rules_test/templates/collection.test.mjs.tmpl`, the chores `starter_packs` wizard (first-run setup), the notification-plugin boundary test (shape for the AI network boundary test), `pdf`/`printing`/`share_plus`.

### 1.4 Missing (must be built)

Food/ingredient/recipe domain and data; allergen/diet tags; nutrient engine; targets; season/region data; price adapter; hard-safety engine; ranking/explanation engine; private profile + consent; preference/safety documents; plan slots; shopping list; tracking; Meal permissions/paths/rules/audit/ARB; **AI Hub: provider config, key storage, transport + adapters, policy/fallback engine, health, tester, management UI, usage; Meal AI tasks and validator.**

### 1.5 Existing files Meal and AI must edit (everything else is untouchable)

| File | Change | Step |
|---|---|---|
| `lib/app/feature_flags.dart` | add `meals`, `aiProviders`, `mealAi` (all `false`) | ML-03 / AI-01 |
| `lib/modules/module_registry.dart` | register `MealsModule` only when `FeatureFlags.meals` | ML-03 |
| `lib/core/permissions/permission.dart`, `permission_policy.dart`, `permission_settings.dart`, `docs/permission_matrix.md` | `PermissionModule.meals`, meal rows, `mealsEnabled`; `manageAiProviders`, `useAi`, `membersCanUseAi` | ML-04 / AI-01 |
| `lib/core/firebase/firestore_paths.dart`, `test/core/firebase/paths_match_rules_test.dart`, `query_limits.dart` | meal + AI paths and caps (`kMaxAiProviders = 8`) | ML-04 / AI-01 |
| `firebase/firestore.rules`, `firestore.indexes.json`, `rules_test/*` | carve-outs (`settings/meals`, `settings/ai`), new blocks, `permissionsKeys()` + `membersCanUseAi`, tests | every data step |
| `lib/core/audit/audit_event_type.dart`, `audit_ref_type.dart`, rules `eventTypes()/refTypes()`, `activity_text*.dart` | `meal.*`, `ai.*` | ML-05 / AI-01 |
| `lib/core/notifications/domain/notification_type.dart`, `delivery_policy.dart` | meal reminder types (Normal by default) | ML-35 |
| `lib/features/dashboard/…` card registration | Meal card via `dashboardCardSpecs` | ML-31b |
| `lib/features/family/presentation/…` (family screen tile list) `[VERIFY exact host]` | one "AI providers" tile, hidden without permission | AI-07 |
| `pubspec.yaml` | `assets/meals/` and `assets/ai/` entries (no packages) | ML-08 / AI-05 |
| `lib/core/localization/arb/app_bn.arb`, `app_en.arb` + the 3 generated files | strings | every UI step |
| Account deletion use case (`features/settings`) | call the private-data eraser | ML-36 (**approval**) |
| `docs/new_collection_checklist.md`, `docs/permission_matrix.md` | append Meal/AI collections | ML-04 / AI-04 |
| `CLAUDE.md` | append Meal rules 78–87 and AI rules 88–97 (Appendix B) | ML-02 (**approval**) |

---

## 2. Decisions (owner defaults apply until you change them)

### 2.1 Meal

| ID | Decision | Default | Why |
|---|---|---|---|
| D-ML-1 | AI | **First-class but optional.** Built as the AI Hub (§4.9) + Meal AI tasks (§4.10). The module is complete and identical with AI off. Flags `aiProviders` and `mealAi` stay `false` until their own gates. | You asked for AI-powered meals; safety and Spark constraints decide *how*. |
| D-ML-2 | Catalogue storage | Bundled versioned JSON asset (`assets/meals/`); per-family custom data in Firestore. | F-18; zero reads; offline. |
| D-ML-3 | Private data location | `users/{uid}/…` (owner-only). | Survives leaving a family; not part of family export. |
| D-ML-4 | Visibility of preferences | Dislikes/avoid tokens **visible to all active members**; reasons and profile private. | Your requirement. |
| D-ML-5 | Dislike policy | `considerDislikes` on/off + `dislikeStrength` mild/strong; default **on + mild**; soft/strong dislikes only. | Your requirement. |
| D-ML-6 | Hard restrictions | Always excluded for each selected participant; no one can weaken them. | Safety invariant. |
| D-ML-7 | Personal mode | Requires family membership. | F-17. |
| D-ML-8 | Meal slots | Data-driven in `settings/meals`; seed breakfast, lunch, snack, dinner; optional sehri, iftar. | Ramadan; household schedules. |
| D-ML-9 | Targets | Family targets per person per serving/slot; personal targets manual; optional adult energy estimate ML-19b `[OWNER]`. | No false precision. |
| D-ML-10 | Nutrition source | Food Composition Table for Bangladesh (INFS, 2013) primary; USDA FDC labelled fallback; Open Food Facts for packaged only. Licence `[VERIFY]` before bundling. | Local dishes. |
| D-ML-11 | Minors/dependants | No personal health profile under 18 in v1; guardian-entered restriction tokens + portion only. | Risk. |
| D-ML-12 | Private-data erasure | Owner may hard-delete private meal documents (ADR 0024). | Privacy. |
| D-ML-13 | Plan editors | Admin/manager edit family plans; members propose. | Responsibility. |
| D-ML-14 | Price source | Manual local price first; Bazar `lastUnitPrice` labelled "historical estimate". | Old price ≠ market price. |
| D-ML-15 | Seasons | Ranking signal, never a hard exclusion; windows are editable data. | Markets vary. |

### 2.2 AI Hub (new)

| ID | Decision | Default | Why |
|---|---|---|---|
| D-AI-1 | Scope | **Module-neutral** `lib/features/ai/` (like the module-neutral `notifications` feature). Meal is consumer #1; Ask AI can be #2. | One provider list for the family, not one per module. |
| D-AI-2 | Transport | **Direct from the device** to the provider over https, behind an `AiTransport` port. A `GatewayTransport` (Cloud Functions, Blaze, ADR 0020) can replace it later without touching domain, rules or UI. `[OWNER]` stays Spark. | F-2. A trusted backend cannot exist on Spark; this is the honest alternative. |
| D-AI-3 | Who manages providers | **Admin and Household Manager** (`Permission.manageAiProviders`; rules `financeManager(f)`). The Household Manager acts only while `moderatorManagesFinance` is on, like dashboard layout and the catalogue. `[OWNER]`: decouple from the finance flag if you want. | Your requirement + F-20. |
| D-AI-4 | Who may *use* AI | `settings/permissions.membersCanUseAi` (admin-only switch, default **false**): admin and Household Manager always; plain members only when it is on. The same switch decides who may **read keys** (rules), so UI and rules cannot disagree. | F-21; least exposure by default. |
| D-AI-5 | Key storage | Provider config (no secret) in `aiProviders/{id}`; the key in a **separate** `aiProviderKeys/{id}` document: write by managers, read by managers and, if `membersCanUseAi`, by active members. The UI never shows a saved key again (only a hint: last 4 characters), supports Replace and Remove. Key documents are hard-deletable (ADR 0026, exception to rule 5). | A device must hold the key to call the provider. See §4.9.7 for the honest limits. |
| D-AI-6 | Provider kinds | `gemini` (native API), `openaiCompatible` (presets: Groq, OpenRouter, OpenAI, custom base URL), `anthropic` (optional adapter, AI-05b). At most **8** providers. Endpoints, default models and docs links are **data** in `assets/ai/provider_presets.v1.json`. | Models and quotas change; none is hard-coded in Dart. |
| D-AI-7 | Fallback | Providers are tried by ascending `priority`; each has its own `enabled`; global `fallbackEnabled` (default on). **The deterministic engine is always the last step and cannot be removed.** | Your requirement. |
| D-AI-8 | Data-use declaration | Each provider carries `dataUse{trainsOnInput: yes/no/unknown, humanReview: yes/no/unknown}`, set by the manager at creation (presets suggest, never assert). Class B data is refused to `yes`/`unknown`. Family switch `allowClassB` default **off**; no v1 task needs it. | Free tiers may train on inputs. |
| D-AI-9 | Activation | A new provider is saved **inactive**. It can become active only after a **passing test**; editing model, base URL, kind or key resets the test and deactivates it. | Prevents a typo or dead key from entering the chain. |
| D-AI-10 | Limits | Per-provider `dailyLimit`/`monthlyLimit` and a per-user daily cap are **advisory client counters** on Spark. Real limits are the provider's own (set a spending cap in the provider console). Optional counts-only family counters (AI-11). | No server to enforce. |
| D-AI-11 | AI authority | AI never decides safety, nutrition, price or availability; every output passes the validator and the engine (§4.9, §6). With AI off the UI is identical. | Invariants AI-1…AI-8. |
| D-AI-12 | Language | Generated text follows the member's language (bn/en). Reason **codes** stay canonical (ARB); AI text is labelled "AI-assisted" and not stored unless the user saves it. | Honesty. |
| D-AI-13 | Health data | **Class C never leaves the device in v1**, including in Personal mode. Personal AI uses recipe/ingredient ids and the user's typed food wish only. | Privacy. |

---

## 3. Product invariants (safety, privacy, honesty)

### 3.1 Restriction levels (typed; never a generic "dislike")

| Level | Example | Behaviour | Visible to family |
|---|---|---|---|
| `allergy` | fish allergy | Hard exclude for that person. | Token only, reason private. |
| `medicalAvoid` | clinician-advised avoid | Hard exclude; labelled *user-entered, not verified*. | Token only. |
| `intolerance` | lactose | Hard exclude or approved substitute (member's choice). | Token only. |
| `religiousEthical` | avoid pork | Hard exclude. | Token only. |
| `strongDislike` | cannot eat hilsa | Hard exclude **if the member marks it so**, else strong penalty per D-ML-5. | Yes. |
| `softDislike` | dislikes bitter gourd | Ranking penalty per D-ML-5 (ignored if the manager turns it off). | Yes. |
| `preference` | likes shutki | Ranking boost only. | Yes. |

**Honest limit (shown in the UI):** the engine enforces only what members have *published*. Each result states "checked against restrictions of X of Y participants"; a member who published nothing is "not shared". The app never says "safe", only "no conflict with shared restrictions".

### 3.2 Privacy
- Private by default and by **rules**: weight, height, BMI, age band, conditions, history, notes, goals, targets, measurements, tracking, consent.
- Family sees only `memberFoodPrefs/{uid}` (avoid/dislike/like tokens, diet pattern).
- Admin/manager have **no** read path to private data (rule 64 pattern). Not in exports, activity, audit, notifications, logs, analytics.
- Consent is explicit and withdrawable; withdrawal removes the family-visible document in the same action.
- Never infer allergy from dislike or disease from BMI. Bangla + English disclaimer: general food-planning information, not medical advice.

### 3.3 Recommendation pipeline (a later stage can never re-admit an earlier rejection)
1. **Scope** – mode, participants, date, slot, servings.
2. **Safety filter** – hard tokens vs the recipe's *derived* allergen/ingredient closure. Unknown composition ⇒ `needsReview`.
3. **Feasibility** – diet pattern, time, equipment, budget ceiling, availability.
4. **Nutrition evaluation** – per-serving values + coverage vs targets.
5. **Preference score** – per D-ML-5.
6. **Context score** – season, region, price freshness, variety, history.
7. **Explain** – reason **codes**, localised from ARB.
8. **Human confirmation** – nothing is auto-eaten or auto-confirmed.

Every result carries `specVersion` and applied rule ids. Ties break by stable id. No `DateTime.now()`, no unseeded `Random`.
**AI may act only after stage 2** (it receives only the ids that survived) and **its output re-enters at stages 3–7**, never before stage 2.

### 3.4 Honesty about data
Unknown nutrient/price/season = `null` with coverage shown, never zero. Seeds record source, version, date, confidence. AI output is untrusted data.

### 3.5 AI invariants
- **AI-1** The deterministic engine is complete without AI; AI off ⇒ identical screens, no error banner.
- **AI-2** AI sees only recipe/ingredient ids and generic text; **never** names, member ids, profile, tracking, measurements, notes (Class C), and never restriction tokens unless Class B is explicitly enabled and the provider says it does not train.
- **AI-3** AI output never sets safety, nutrition, price or availability; those are recomputed. AI-proposed ids must resolve in the catalogue and in the *eligible* set.
- **AI-4** An AI-created recipe is an `unverified` draft with derived allergens; it cannot enter a plan for participants with restrictions until a manager promotes it.
- **AI-5** Keys never appear in logs, audit, activity, notifications, exceptions, `toString`, analytics, exports or screenshots of the UI; prompts and responses are not logged or stored.
- **AI-6** Every AI result is labelled "AI-assisted" and is dismissible; nothing is applied without a human tap (draft-then-confirm).
- **AI-7** A provider the manager has set inactive is **never** called; a provider without a passing test is never active.
- **AI-8** Network failure, quota, bad output or no providers degrade to the deterministic result, silently for the user and visibly for the manager (status chips).

---

## 4. Architecture and data design

### 4.1 Folder layout (create a slice only when its step starts)
```text
lib/features/meals/
  meals_module.dart  meals_entries.dart
  catalog/{data,domain,presentation}     recipes/{...}      profiles/{...}
  nutrition/{domain,presentation}        context/{domain}   pricing/{data,domain,presentation}
  recommendations/{domain,presentation}  planning/{...}     shopping/{...}
  tracking/{...}     settings/{...}      ai/{domain,presentation}   (Meal AI tasks, M-B)
lib/features/ai/                           (module-neutral AI Hub, M-A)
  domain/        provider_config.dart  provider_kind.dart  data_class.dart  data_use.dart
                 provider_order.dart   ai_task.dart  ai_request.dart  ai_result.dart  ai_error.dart
                 ai_policy.dart        provider_health.dart  circuit_breaker.dart  eligibility.dart
                 usage_counters.dart   ai_gateway.dart  ai_response_validator.dart  usecases/
  data/          firestore_ai_provider_repository.dart  firestore_ai_key_repository.dart
                 direct_http_transport.dart  (the ONLY file that opens a socket)
                 adapters/{gemini,openai_compatible,anthropic}_adapter.dart
                 local_health_store.dart  local_usage_store.dart
  presentation/  ai_providers_screen.dart  provider_sheet.dart  test_chain_sheet.dart  ai_settings_screen.dart ...
assets/meals/  ingredients.v1.json  recipes.v1.json  seasons.v1.json  tags.v1.json  SOURCES.md
assets/ai/     provider_presets.v1.json   SOURCES.md
tools/validate_meal_seed.dart   tools/validate_ai_presets.dart
test/architecture/ai_network_boundary_test.dart
```
`domain/` is pure Dart. Recommendation, nutrition, season, safety, affordability, shopping, **AI policy, health, eligibility, validator** are pure engines.

### 4.2 Firestore collections

**Family-visible** (`families/{f}/…`, active members read):

| Path | Purpose | Writer |
|---|---|---|
| `settings/meals` | slots, default participants, budget, region, dislike policy, target policy, proposal switches, weights | admin/manager (server-required) |
| `memberFoodPrefs/{uid}` | avoid/dislike/like tokens, diet pattern, `sharedAt` | **that member only** |
| `mealIngredients/{id}` | family custom ingredients/aliases | manager |
| `mealRecipes/{id}` | family recipes/adaptations (incl. promoted AI drafts) | manager/creator |
| `mealPrices/{ingredientId}` | manual local prices | manager |
| `mealSlots/{yyyyMMdd}_{slotKey}` | one planned slot: status, snapshot, servings, participants, `rev` | planner |
| `mealReactions/{slotId}_{uid}` | reaction/proposal (reason **code**) | that member |
| `mealShoppingLists/{weekKey}` | aggregated list, checked state | permitted members |
| **`settings/ai`** | AI policy: `enabled`, `allowClassB`, `fallbackEnabled`, cooldown/retry defaults, `enabledTasks` (`;`-joined), per-user daily cap | `financeManager` (server-required) |
| **`aiProviders/{providerId}`** | provider config, **no secret** (§4.9.2) | `financeManager` (server-required) |
| **`aiProviderKeys/{providerId}`** | the API key only | `financeManager` write; read per D-AI-4 |
| *(optional, AI-11)* `aiUsage/{yyyy-MM}` | counts only: calls, failures, by provider | any permitted AI user (increment-only) |

**Private** (`users/{uid}/…`, owner only, hard-deletable by owner): `mealPrivate/profile`, `mealPrivate/targets`, `mealPrivate/consent` (incl. optional `aiClassB`), `mealPersonalSlots/{yyyyMMdd}_{slotKey}`, `mealLogs/{logId}`, `mealMeasurements/{id}`.

Deterministic slot documents (like chore occurrences, ADR 0009), no per-plan header, no `mealEvents`/`mealFeedback` (slot `status` + `mealReactions` cover them).

### 4.3 Conventions
`schemaVersion`, `createdAt/By`, `updatedAt/By` on every document (`BaseMapper`); soft delete for family data, hard delete for private data and for AI key documents; `monthKey` + `dateKey` on slots/logs; month queries `.limit(kMaxMealSlotsPerMonth = 160)` / `kMaxMealLogsPerMonth = 400` `[VERIFY]`; `kMaxAiProviders = 8`; `rev` int on slots (`request.resource.data.rev == resource.data.rev + 1`).
Snapshots (title bn/en, ingredient lines `{ingredientId, milliQty, unit}`, nutrient map with coverage, cost paisa, `catalogVersion`, `specVersion`, **`origin: catalogue|family|aiDraft`**) make history immune to later edits. **Snapshots never store any participant's restrictions or health data, and never store a prompt, a response or a provider name.**

### 4.4 Rules plan (F-7, R-11)
- Each collection = its own small `match`; helpers composed from `canReadFamilyData`, `verified`, `createsAsSelf`, `writesAsSelf`, `dateKeyOk`, `monthKeyOk`, `financeManager`, `isActiveMember`.
- Closed key sets (`keys().hasOnly`) and size caps. **Rules cannot validate each element of a list.** Token lists are a single `;`-joined string with one `matches()` regex plus a length cap, e.g. `^([a-z]{3}:[a-z0-9_]{1,40};){0,60}$` `[VERIFY in emulator]`; element validity beyond that lives in the use case/mapper and the app tolerates a malformed entry on read (rule 45 stance).
- `memberFoodPrefs/{uid}`: only `isSelf(uid)` and active member; **no** manager path.
- `users/{uid}/meal*`: `isSelf(uid)` only, `verified()` for writes.
- Each step records **(a)** expression-budget headroom and **(b)** `firestore.rules` size in KB. If a block approaches the budget, split the validator; never extend `choreOccurrences`. Because CLI publishing failed with 409 on a large file, **do not add comments or helpers that nothing calls**; the owner publishes from the console if the CLI still fails.
- Every rule: one allowed + one denied test; mapper output pushed through the rules (contract fixtures).

### 4.5 Write classification (rules 15, 16, 26)
Everyday (one batch, no probe, queues offline): save own prefs/profile/targets, log a meal, edit/confirm a plan slot, react, tick a shopping item.
Needs server (fail fast offline): `settings/meals`, family prices/ingredients/recipes, consent withdrawal, private-data erase/export, **all `settings/ai`, provider, key and test writes**, `membersCanUseAi`.
AI calls themselves are online-only by nature; offline ⇒ deterministic path (AI-8).

### 4.6 Bangladesh data model
- **Names:** `nameBn`, `nameEn`, aliases incl. Banglish (`ilish`, `hilsha`, `ilisha`), regional local names.
- **Tags** (`tags.v1.json`): hierarchical ids `ing:ilish → grp:fish_finfish → alg:fish`; `alg:peanut|egg|milk|shellfish|gluten|soy|tree_nut|sesame|mustard`; `diet:vegetarian|vegan|halal_ok`; cross-contact `may:…` only when the source says so. Safety matching uses **closure**.
- **Seasons** (`seasons.v1.json`): editable windows for the six seasons (গ্রীষ্ম, বর্ষা, শরৎ, হেমন্ত, শীত, বসন্ত), Gregorian month/half-month ranges `[VERIFY with local expertise]`. Availability = `{regionId|*, seasonIds|yearRound, confidence, source}`; regulated windows (fishing bans) are data with source `[VERIFY]`.
- **Regions:** division → district; optional market type; user override.
- **Meal patterns:** rice+dal+bhaji+protein, khichuri, bhorta, roti-based, sehri/iftar sets, festival menus as recipe tags.

### 4.7 Nutrition model
Per-100 g edible values as integer milli-units of each nutrient's canonical unit; `null` = unknown. Recipe totals ÷ servings; coverage = share of ingredient mass with a known value; half-up rounding documented. Nutrients are data (`energy, protein, carbohydrate, fat, satFat, fibre, sugars, sodium, potassium, calcium, iron, zinc, vitA, vitC, folate, b12`); **targets select which matter**.
**Targets:** `MealTarget{kind: nutrient|foodGroup, key, min?, max?, basis: perServing|perSlot|perDay, mode: guide|display, source: user_preference|family_policy|clinician_entered}`; food groups are data (`veg_g`, `fish_meat_egg_g`, `pulse_g`, `grain_g`, `fruit_g`, `dairy_g`): "vegetables ≥ 150 g per lunch serving" is a food-group target, "protein ≥ 20 g" a nutrient target. Presets are editable data labelled "general guidance, not clinical".

### 4.8 Personal biomedical information
Profile (BMI inputs, goal, conditions, notes) is **private**. The engine acts only on *explicit, member-set guidance flags and targets* (`limitSodium`, `limitSugar`, `limitSatFat`, `higherFibre`, `softTexture`, numeric targets), each with a `source`; it **never derives a flag from a condition's name**. A condition triggers one thing: a "follow your clinician's advice; set your own limits here" prompt. BMI only from valid height+weight with its limitations. Goals select conservative presets; no automatic energy prescription; no weight-loss goal where age or a flag indicates higher risk — the UI points to a professional `[OWNER][REVIEW]`.

---

### 4.9 The AI Hub: provider system design

#### 4.9.1 What the family gets
Admin and Household Manager open **Family → AI providers** and can: **add** a provider (preset or custom), **paste its key**, **reorder** the fallback chain (drag, or Move up/Move down), **activate/deactivate**, **test one provider or the whole chain**, edit model and limits, set the data-use declaration, **replace or remove a key**, **remove a provider** (archive). Everyone else sees only "AI available / not available".

#### 4.9.2 Data

`aiProviders/{providerId}` (id generated once per intent):

| Field | Meaning |
|---|---|
| `kind` | `gemini` / `openaiCompatible` / `anthropic` |
| `preset` | `groq`, `openrouter`, `openai`, `custom`, … (from the preset asset; `custom` = admin only) |
| `label` | 1–40 chars, shown in lists |
| `baseUrl` | `https://…` only; empty = preset default; ≤ 200 chars |
| `model` | model id string, pattern-checked; never from a hard-coded list |
| `priority` | integer, ascending = tried first; ties by id |
| `enabled` | bool (see D-AI-9) |
| `timeoutMs`, `maxRetries` | bounded ints (policy defaults come from `settings/ai`) |
| `dailyLimit`, `monthlyLimit` | advisory ints, 0 = none |
| `dataUse` | `trainsOnInput`, `humanReview`: yes/no/unknown |
| `supportsJson` | bool (capability flag; unknown ⇒ validator-only) |
| `keyHint`, `keyUpdatedAt` | last 4 characters + time; **no key** |
| `lastTest` | `{at, ok, code, latencyMs}` — **no content** |
| stamps | `schemaVersion`, `createdAt/By`, `updatedAt/By`, `deletedAt/By` (soft delete) |

`aiProviderKeys/{providerId}`: `apiKey` (8–400 chars), stamps. Nothing else.

#### 4.9.3 Rules (one small validator per transition, F-7)

| Transition | Who | Allowed when |
|---|---|---|
| create provider | `financeManager` + `verified()` + `createsAsSelf()` | closed key set, `enabled == false`, https `baseUrl`, `preset == 'custom'` only for admin, `priority` int, ≤ caps |
| edit label/limits/dataUse | `financeManager` | `affectedKeys().hasOnly([label, timeoutMs, maxRetries, dailyLimit, monthlyLimit, dataUse*, updated*])` |
| edit endpoint (`kind`, `preset`, `baseUrl`, `model`) | `financeManager` | result has `enabled == false` and `lastTest` removed |
| **reorder** | `financeManager` | `affectedKeys().hasOnly(['priority','updatedAt','updatedBy'])` (batch of ≤ 8, no lookups) |
| **activate** | `financeManager` | `enabled` false→true only if `resource.data.lastTest.ok == true` |
| **deactivate** | `financeManager` | only `enabled` true→false |
| record test | `financeManager` | only `lastTest` (+ stamps) changes; `code` from a closed list |
| remove provider | `financeManager` | `softDeleteOnly()` and `enabled == false` |
| key set/replace | `financeManager` | key doc `hasOnly(keys)`, string length bounds |
| key remove | `financeManager` | hard delete (ADR 0026) |
| key **read** | `financeManager`, or an active member while `permissions.membersCanUseAi == true` (`membersMayInvite` pattern) | one `get` |
| provider list **read** | any active member | config holds no secret |

Use cases also enforce (rules cannot pair documents cheaply): a key change clears `lastTest`, sets `enabled=false`, updates `keyHint` in the **same batch**; `priority` values stay contiguous.
`settings/ai` gets a `s != 'ai'` carve-out in the generic block plus its own block. `permissionsKeys()` gains `membersCanUseAi`.

#### 4.9.4 Runtime: gateway, fallback, errors

`AiGateway.run(task, payload)`:
1. Gate: `FeatureFlags`, `settings/ai.enabled`, task enabled, `ref.can(useAi)`, online. Otherwise return `NoAi` (deterministic path).
2. Build the **eligible list** (pure `AiEligibility`): enabled, not archived, key present, `lastTest.ok`, health allows (not cooling/misconfigured/circuit open), within advisory limits, `dataUse` compatible with the task's data class, capability fits (JSON needed?).
3. Try providers in priority order via the adapter. Each attempt yields a typed `AiError` or a result.
4. Validate the result (`AiResponseValidator`, §4.9.6). A response that fails validation counts as `badResponse` for that provider and **may** fall through once to the next provider; after that, deterministic.
5. Return `AiResult{ servedBy: providerId?, attempts: [{providerId, code, latencyMs}] }` — counts and codes only, no content.

Error → action table (pure `AiPolicy`, unit-tested with a fake clock):

| Error | Meaning | Action |
|---|---|---|
| `network` / `timeout` | transient | retry up to `maxRetries` with exponential backoff + jitter (base 500 ms, cap 4 s); then next provider; count toward circuit breaker |
| `rateLimited` (429) | rate limit | honour `Retry-After` (cap 10 s) for one retry, else next provider; set `cooldownUntil` |
| `quotaExhausted` | daily/monthly quota | **no retry**; cooldown until next local day (or provider hint); next provider |
| `serverError` (5xx) | provider fault | one retry, then next provider; breaker counts |
| `authFailed` (401/403) | key invalid/revoked | **no retry**; mark `misconfigured`; next provider for *this* call; manager sees a red chip |
| `modelNotFound` (404) | bad model id | like `authFailed` |
| `badRequest` (400/422) | **our** payload is wrong | **no retry, no fallback** (another provider would fail too); deterministic result; log code only |
| `safetyBlocked` | provider refused the content | no retry; deterministic; do not try other providers for the same payload |
| `badResponse` | not JSON / schema fail | next provider once; then deterministic |
| `consentMissing` / `classBlocked` | data-class rule | provider skipped (not an error); if none remain ⇒ deterministic |
| `noProviders` | none eligible | deterministic, no error screen |

Circuit breaker: N = 3 consecutive failures opens a provider for `cooldownMinutes` (default 5); then one half-open probe; success closes it. Health and advisory counters are **device-local** (`SharedPreferences`, per family key, cleared on sign-out) so ordinary calls cause **no Firestore writes** (F-7, Spark). All numbers above are defaults in `settings/ai`, not constants in widgets (rule 65 stance). No hedged/parallel calls (cost and privacy).

#### 4.9.5 Provider management UI

```text
AI providers                                         [ + Add ]
Tried from top to bottom. The built-in engine is always last.
┌──────────────────────────────────────────────────────────────┐
│ 1  ⠿  Gemini · <model>                  ● Ready      [ on  ] │
│       Last test ✔ 2 Dec 14:05 · 420 ms          [Test] [⋮]   │
├──────────────────────────────────────────────────────────────┤
│ 2  ⠿  Groq · <model>      ⏸ Cooling down until 14:30 [ on  ] │
├──────────────────────────────────────────────────────────────┤
│ 3  ⠿  OpenRouter · <model>   ✖ Key rejected, replace [ off ] │
├──────────────────────────────────────────────────────────────┤
│ ⚙  Built-in meal engine                     always on, last  │
└──────────────────────────────────────────────────────────────┘
[ Test the whole chain ]        Who can use AI: Managers only ›
```
- **Rows:** status = icon + label + colour (never colour alone, rule 13): `Ready`, `Not tested`, `Test failed`, `No key`, `Cooling down until …`, `Quota used up`, `Key rejected`, `Off`.
- **Reorder:** drag handle **and** Move up / Move down in `⋮`, also as TalkBack custom actions (rule 76). One batch writes the new contiguous priorities.
- **Switch:** turning on a never-tested provider runs the test first; failure keeps it off and explains why (localised from the error code).
- **Add sheet:** preset picker (Gemini, Groq, OpenRouter, OpenAI, Custom) → label → key (obscured, paste, never shown again) → model (typed, or picked from the provider's model list when the preset supports it `[VERIFY]`) → data-use declaration (with a plain warning about free tiers) → limits → **Test & save (inactive)**. Custom base URL is admin-only and https-only.
- **⋮ menu:** Test, Edit, Replace key, Remove key, Move up, Move down, Remove provider.
- **Test the whole chain:** runs one provider at a time in order and shows each result and "this one would answer".
- **States:** loading, empty ("No AI provider yet; Meal works without one"), error, offline ("needs internet"), read-only banner for people without `manageAiProviders`.
- Entry: one tile in Family settings; hidden without permission. Strings bn + en; text scale 2.0 overflow test; 48 dp targets.

#### 4.9.6 Testing a provider, and the untrusted-output validator
- **Test** (`TestAiProvider`, server-required): sends the fixed neutral prompt "Return JSON `{"ok":true}`" (Class A, no user data) with a 15 s timeout through the **same adapter** the gateway uses, maps the outcome to a closed code (`ok, network, timeout, auth, quota, rateLimited, model, response, server`), measures latency, and writes **only** `lastTest{at, ok, code, latencyMs}` and the activation precondition. Never stores or logs the response.
- **`AiResponseValidator`** (pure): JSON only; per-task schema; every id resolves in the catalogue and, for plan tasks, in the *eligible* set; the schema has **no nutrition, price or safety fields**; free text passes a claim filter (numbers next to nutrient words, "cures/treats/prevents", disease names) or is dropped for the deterministic text; hostile instructions ("ignore allergies") have nowhere to land because only ids are consumed.

#### 4.9.7 Security and honesty (what a Spark-only design cannot do)
- **A key stored in Firestore is readable by anyone the rules allow.** With `membersCanUseAi` off that is only admin and Household Manager; with it on, every active member's device can fetch it, and a technically skilled member could extract it. Firestore's encryption at rest protects from outsiders, not from members. The UI says this in one plain sentence before the switch can be turned on.
- **Mitigations:** keys are write-only in the UI; Replace/Remove (hard delete) rotates instantly; use **restricted, capped keys** created for this family (provider-side spending cap, only the needed API); prefer free/low-cap keys; the app reminds managers to rotate a key **when a member who could read it leaves** (a non-blocking hint on the remove-member flow); no key is ever written to disk by the app except the Firestore cache, which `CacheWipe` clears at sign-out; health/usage local stores are also cleared.
- **Transport:** https only (domain validation + transport guard); one file opens sockets (`direct_http_transport.dart`, enforced by `ai_network_boundary_test`); custom hosts are admin-only and receive Class A only unless declared `trainsOnInput: no`; redirects are not followed to another host.
- **Redaction:** key and prompt types override `toString`; a test greps logs/exceptions for the key; failures carry codes only.
- **Option later:** Blaze + Cloud Functions gateway (ADR 0020) removes keys from devices entirely; `GatewayTransport` replaces `DirectHttpTransport` and the key documents become unused. Nothing else changes.
- **Terms:** Google's Gemini API terms for unpaid services allowed content to be used to improve products with human review (read 2026-11-12, `https://ai.google.dev/gemini-api/terms_preview`); paid services stated they do not. Groq, OpenRouter, OpenAI terms and every price/quota/model name `[VERIFY]` at AI-05; presets never assert a data-use value, they suggest `unknown`.

#### 4.9.8 Cost, latency, offline
No Firestore write per AI call. Reads: provider list (≤ 8 docs) on the AI screen only; the gateway uses a cached provider list (kept 60 s after last use, like `monthRetentionProvider`) and one `get` per key used, cached for the session. **No Home listener.** AI is never on the critical path of a screen: the deterministic result renders first, the AI result arrives as an optional refinement within the call timeout.

### 4.10 Meal AI tasks (what "AI-powered meals" means)

| Task id | Data class | Input | Output (validated) | Consumer | AI off |
|---|---|---|---|---|---|
| `meal.explain` | A | recipe ids + reason **codes** + language | ≤ 3 short sentences, claim-filtered | result cards, "why this?" | ARB reason text |
| `meal.query_parse` | A | the member's typed wish ("কম খরচে সবজি দিয়ে রাতের খাবার") | structured filters: slot, max time, include/exclude ingredient ids, budget band, tags; may only **narrow**, never widen | search box | normal filters |
| `meal.plan_compose` | A | the **eligible** recipe ids (after stage 2) + slot structure + counts | one id per slot, no repeats inside N days | week builder "Suggest week" | engine's own ranking |
| `meal.recipe_draft` | A (B only with consent) | pantry ingredient ids or a dish idea | draft recipe: ingredient ids from the catalogue, milli-quantities, steps; saved `unverified` | recipe editor "Draft with AI" | blank editor |
| `meal.substitute` | A | ingredient id + role | candidate ingredient ids | ML-30 | catalogue-tag substitutes |
| `meal.shopping_tidy` | A | aggregated list ids | grouping by market section + bn/en names; **quantities stay engine-computed** | shopping list | engine order |
| `meal.instruction_polish` | A | recipe steps | simpler Bangla/English steps labelled AI-assisted | recipe detail | original steps |

**Not in v1 (needs a separate decision):** photo recognition, parsing a member's free-text meal log (Class C, would need per-action consent), a free-form chat assistant (would need draft-then-confirm intents calling the same use cases as the UI).

---

## 5. Phased plan

Each step: **Type**, **Depends**, **Files**, **Done when**. Every step also: tests written with the code; `dart format`, `flutter analyze` (zero issues), `flutter test --exclude-tags golden`; rules emulator if rules/data changed (record budget headroom and rules size); `node tools/check_indexes.mjs` if indexes changed; ARB keys in both ARBs **and** the three generated files; report real output; update the status column; stop.

### M0 — Confirm and decide
| ID | Step | Depends | Files | Done when |
|---|---|---|---|---|
| ML-01 | **Baseline & audit confirmation.** Run `flutter analyze`, `flutter test --exclude-tags golden`, the rules emulator. Record pass/fail counts, the known 673/33 combined rules result, **`firestore.rules` size in KB and line count**, expression headroom, the Home listener census (13), and whether the rules are currently published. No production code. | – | NEW `docs/MEAL_MODULE_AUDIT.md` | Numbers recorded; §1 corrected where a run disagrees. |
| ML-02 | **ADRs + CLAUDE.md rules.** ADR 0021 privacy & safety; 0022 catalogue source & licensing; 0023 recommendation policy; 0024 private-data hard-delete; **0025 AI Hub: direct transport on Spark, data classes, no-HTTP-package decision**; **0026 AI keys in Firestore: visibility, hard delete, mitigations**. Append Appendix B to `CLAUDE.md` **after your approval**. | ML-01 | NEW `docs/decisions/0021–0026`; EDIT `CLAUDE.md` | You answered every `[OWNER]` item in §2 or accepted defaults. |

### M1 — Meal shell and security
| ID | Step | Depends | Files | Done when |
|---|---|---|---|---|
| ML-03 | Module shell, hidden by flag. `MealsModule`, `MealsHomeScreen` with **Family / Personal** switch, entries list, route constants, `FeatureFlags.meals=false`. | ML-02 | NEW `meals_module.dart`, `meals_entries.dart`, presentation; EDIT `feature_flags.dart`, `module_registry.dart`, `AppRoutes`, ARB | Flag off ⇒ no tab, no route, nav tests green. Flag on in a test ⇒ tab appears. |
| ML-04 | Permissions, paths, limits: `viewFamilyMeals`, `planFamilyMeals`, `manageMealSettings`, `manageMealCatalog`, `proposeMeals`, own-data `manageOwnMealProfile`, `manageOwnMealTracking`; `PermissionModule.meals`, `mealsEnabled`; paths for §4.2 Meal collections; caps. | ML-02 | EDIT permission files, `firestore_paths.dart`, `query_limits.dart`, matrix doc, checklist; tests | Matrix regenerated and green; module-off denies every Meal permission. |
| ML-05 | Audit vocabulary: `meal.settings_updated`, `meal.plan_slot_confirmed/cleared`, `meal.recipe_created/updated/archived`, `meal.ingredient_created/updated/archived`, `meal.price_set`, `meal.shopping_list_created`; refTypes `mealSlot/mealRecipe/mealIngredient/mealSettings`. **No** profile/tracking/prefs events. | ML-04 | EDIT audit files, rules lists, `activity_text*.dart` | Dart/rules mirror green; test proves no meal param key is health-related. |

### M2 — Catalogue and recipes
| ID | Step | Depends | Files | Done when |
|---|---|---|---|---|
| ML-06 | Units, nutrients, ingredient domain (fixed-point, nullable, aliases, archive/version). | ML-02 | NEW `catalog/domain/*` | Conversion, unknown-nutrient, alias, versioning tests. |
| ML-07 | **Tag taxonomy and closure.** | ML-06 | NEW `tag_taxonomy.dart`, `assets/meals/tags.v1.json` | hilsha ⊂ finfish ⊂ fish allergy; peanut vs tree-nut distinct; unknown tag rejected. |
| ML-08 | **Bangladesh starter ingredient dataset + validator** (~150–250 reviewed ingredients). Provenance on every row; nutrients only when sourced. | ML-06/07 | NEW `assets/meals/*.json`, `tools/validate_meal_seed.dart`; EDIT `pubspec.yaml` | Validator fails on duplicate id, bad unit, missing provenance, unknown tag, unsourced nutrient. **You review the data.** |
| ML-09 | Catalogue repository (asset loader, family overrides, version pinning) + bn/en search. Decide normaliser reuse (F-15) with you first. | ML-08 | NEW `catalog/data/*` | Loads offline; family custom never mutates the asset; search bounded; Banglish alias hits. |
| ML-10 | Recipe domain + validation (derived allergens; manual tags may add, never remove; `origin`). | ML-07/09 | NEW `recipes/domain/*`, `recipes/data/*` | Rejects missing quantity, servings ≤ 0, unknown ingredient, contradictory tags. |
| ML-11 | Starter recipe dataset (~60–100 dishes incl. sehri/iftar). | ML-10 | NEW `assets/meals/recipes.v1.json` | Validator passes; allergens derive from ingredients; you review. |
| ML-12 | Recipe screens: browse/filter/detail; family recipe editor (permission-gated). | ML-10/04 | NEW `recipes/presentation/*` | Seeded recipes browsable; authorised user creates a family recipe; global data untouched. |

### M3 — Preferences, profile, privacy
| ID | Step | Depends | Files | Done when |
|---|---|---|---|---|
| ML-13 | **Food preferences & restrictions** + `memberFoodPrefs/{uid}` + editor + **"Family food preferences" screen** (everyone sees everyone's dislikes/avoid tokens, never reasons). | ML-07/04 | NEW `profiles/*`; rules + tests | Only the owner writes; admin write denied; others read; an allergy cannot be downgraded by any policy object (type-level). |
| ML-14 | **Private profile** (age band, height, weight, activity, goal, conditions, notes, guidance flags); skippable wizard; BMI with explanation. | ML-04 | NEW `profiles/…`; rules `users/{uid}/mealPrivate/*` | Owner CRUD; admin/other member/other family denied; no health value reachable from `membersProvider`. |
| ML-15 | **Consent & sharing**: publish to family, withdraw, export/erase my meal data. | ML-13/14 | NEW consent domain/use cases/UI | Withdrawal deletes the family-visible doc; erase removes all `users/{uid}/meal*`; offline tested. |
| ML-16 | **Family meal settings** (`settings/meals`): slots, participants, budget, region, season mode, **dislike policy**, target policy, proposal switches, weights; carve-out in the generic settings block. | ML-04/13 | NEW `settings/*`, rules carve-out, audit | Non-manager write denied; absent doc ⇒ defaults; policy object has **no field** able to disable hard restrictions. |
| ML-17 | Guests and household dependants (restriction tokens + portion only). | ML-13 | NEW `participant.dart`, UI sheet | A guest with "no fish" excludes fish recipes for that plan; nothing persisted beyond the slot. |

### M4 — Nutrition, season, price
| ID | Step | Depends | Files | Done when |
|---|---|---|---|---|
| ML-18 | **Nutrition engine** (pure). | ML-06/10 | NEW `nutrition/domain/*` | Hand-calculated fixtures; missing stays unknown; exact scaling. |
| ML-19 | **Targets & UI** (nutrient + food-group, presets, per-person basis). | ML-18/16/14 | NEW `targets/*`, UI | Validation, conversion, allocation tests; labels distinguish user- vs clinician-entered. |
| ML-19b | *(optional `[OWNER][REVIEW]`)* adult-only energy estimate. | ML-19 | … | Skipped unless approved. |
| ML-20 | **Season/region/availability engine** + `seasons.v1.json`. | ML-08 | NEW `context/domain/*` | Boundary dates, overlap, region override, unknown availability. |
| ML-21 | **Price & affordability**: integer-paisa cost, manual `mealPrices`, Bazar `lastUnitPrice` via existing providers (read-only). | ML-10/16/04 | NEW `pricing/*`, rules | Works with no Bazar data; cannot write to Bazar; labelled "historical"/"manual" with date. |

### M5 — Recommendation engine (deterministic)
| ID | Step | Depends | Files | Done when |
|---|---|---|---|---|
| ML-22 | **Hard-safety engine**: participants → excluded recipes, reason codes omit the medical reason; unknown composition ⇒ `needsReview`. Exposes the **eligible id set** that AI may later see. | ML-07/10/13/17 | NEW `safety_filter.dart` | Table + property tests: no excluded recipe reaches ranking; "X of Y shared" computed. |
| ML-23 | **Ranking + explanations** (reason codes). | ML-18–22 | NEW `recommendations/domain/*` | Same input + `specVersion` ⇒ identical order; scoring cannot raise an excluded recipe. |
| ML-24 | **Family recommendation use case + UI** with *why*, cost, nutrients+coverage, who-was-checked, "no safe match". | ML-23/16 | NEW presentation, planning use case | S1–S3 pass. |
| ML-25 | **Personal recommendation** from the owner's profile/targets/budget; works with an empty profile. | ML-23/14/19 | NEW personal use case/UI | Profile data absent from family inputs, logs, result payloads. |
| ML-26 | **Safety corpus gate**: golden-table + property suite, hilsha scenario, mutation check. | ML-22–25 | NEW `…/safety_corpus_*` | Green before any plan UI ships. |

### M6 — Plans, shopping, dashboard
| ID | Step | Depends | Files | Done when |
|---|---|---|---|---|
| ML-27 | Family `mealSlots` model/repo/rules: deterministic ids, `rev`, statuses `suggested/confirmed/cooked/skipped`, snapshot, bounded month query. | ML-24/04 | NEW `planning/*` | Duplicate slot impossible; stale `rev` rejected; regenerate never overwrites `confirmed`. |
| ML-28 | Personal `mealPersonalSlots` (private). | ML-25/27 | NEW personal repo, rules | Admin/other member denied. |
| ML-29 | **Plan builder UI**: day/week, regenerate one slot, manual pick, servings/participants, proposals/reactions; `MonthSwitcher`/`DaySectionHeader`; no second calendar library. | ML-27/28 | NEW `planning/presentation/*` | Build a week, edit a slot; offline edit queues. |
| ML-30 | Meal detail, **substitutions** (re-run safety + nutrition + cost before save), cooking view. | ML-22/27 | NEW substitution domain/UI | A substitute adding an avoided token is rejected; totals recalculated. |
| ML-31 | **Shopping list**: aggregate confirmed slots, unit-normalise, pantry subtraction, manual items; separate from Bazar; optional hand-off; share/print with existing `share_plus`/`pdf`. | ML-27/21 | NEW `shopping/*`, rules | Repeated ingredients sum exactly; list edits never change plan or Bazar. |
| ML-31b | **Dashboard card "Today's meal"** via `dashboardCardSpecs` and `DashboardResolver`. The card reads a derived provider and opens **no listener of its own**. `[OWNER]`: either raise the census ceiling from 13 to 14 with a written reason, or make the card a tap-through that appears only after the Meal tab has loaded. | ML-29 | EDIT dashboard registration; NEW card | `home_listener_census_test` still passes with its documented number. |

### M7 — Tracking
| ID | Step | Depends | Files | Done when |
|---|---|---|---|---|
| ML-32 | Tracking domain + private storage: `planned→eaten/partly/skipped/replaced`, unplanned entries, portion, time, note, snapshot. Optional photo without Cloud Storage: small inline thumbnail like Bazar `Item.imageData` or device-local `[OWNER][VERIFY size limits]`. **A plan never auto-marks eaten.** | ML-28/14 | NEW `tracking/*`, rules | Own log/edit/delete; others denied; totals keep unknowns. |
| ML-33 | Quick-log UI (≤ 2 taps), "ate something else", history, summary vs targets. | ML-32 | NEW presentation | History paged and bounded. |
| ML-34 | Progress & feedback: non-judgemental summaries (no shame streaks), explicit-action preference learning that can **never** relax safety. **No meal points in the engagement/stats system.** | ML-33/23 | NEW insights | No streak-loss copy; learning touches ranking weights only. |

### M8 — Quality
| ID | Step | Depends | Files | Done when |
|---|---|---|---|---|
| ML-35 | Reminders via `ReminderPlanner`/`ReminderScheduler` (plan, cook, log); register meal notification types in `notification_type.dart` and `DeliveryPolicy` (default **Normal**); generic text (rules 61–63, 73, 75). | ML-29/33 | EDIT planner inputs, notification types, ARB | Per-user off switch; no names/health in text; `ReminderPrecedence` honoured. |
| ML-36 | Account lifecycle: private-data eraser before profile soft-delete (**approval**), export, `BACKUP_RESTORE.md`/`ACCOUNT_LIFECYCLE.md`, cache-wipe verified. | ML-15 | EDIT settings use case | Deleting an account removes `users/{uid}/meal*`; resumable. |
| ML-37 | Security & privacy review: cross-family, member↔member, admin, consent withdrawal, forged ids, oversize, unknown keys, **leak scan** of audit/activity/logs/notifications for health data **and for AI keys/prompts**. | all data steps | NEW `docs/meals_security_review.md` | Emulator suite green; limitations recorded. |
| ML-38 | Read budget & offline: measure listeners/reads for a family of 5 + a month of data; offline create → reconnect idempotent. | ML-29–33 | NEW `docs/meals_read_budget.md` | Numbers recorded; no unbounded query (feeds `QUOTA_AUDIT.md`). |
| ML-39 | Localisation, a11y, themes: complete bn/en, Bangla digits/units, allergen warnings text + icon, 48 dp, text scale 2.0, light/dark goldens. | ML-29–34 | ARB, widgets, gallery | No hard-coded strings; overflow tests green. |
| ML-40 | **Acceptance & release gate** (§8, incl. AI scenarios if M-A/M-B ship). Android device test incl. poor network; owner sign-off; then `FeatureFlags.meals = true` (and, separately, `mealAi`). | ML-37–39 (+ AI-12, ML-48 if shipping AI) | NEW `docs/meals_acceptance.md` | You approve enabling. |

---

## 6. M-A — AI Hub (module-neutral; can start right after ML-02)

All steps keep `FeatureFlags.aiProviders = false` until AI-12 passes. AI-01…AI-04 do not depend on any Meal step, so this track can run **in parallel** with M2–M5.

| ID | Step | Depends | Files | Done when |
|---|---|---|---|---|
| AI-01 | **Shell, permissions, vocabulary.** Flags `aiProviders`, `mealAi`; `Permission.manageAiProviders` and `useAi` (family module); `PermissionSettings.membersCanUseAi`; paths; `kMaxAiProviders`; audit types `ai.provider_added/updated/reordered/toggled/removed`, `ai.key_changed`, `ai.settings_updated` (params: provider id, kind, flag; **never** key, hint, model text beyond id, prompt); refTypes `aiProvider/aiSettings`. | ML-02 | EDIT flags, permission files, paths, limits, audit files, rules lists, matrix doc; tests | Matrix regenerated; `manageAiProviders` = admin, or Household Manager while `moderatorManagesFinance`; `useAi` = managers always, members only with `membersCanUseAi`; audit mirror test green. |
| AI-02 | **Domain model (pure).** `AiProviderConfig`, kinds, `AiDataUse`, `AiDataClass`, `AiTask`, `AiRequest/AiResult`, closed `AiError` taxonomy, `ProviderOrder` (move up/down, normalise to contiguous priorities, ties by id), validators (https URL, model pattern, bounds), `maskKey`/`keyHint`. | AI-01 | NEW `ai/domain/*` + tests | Reorder, normalise, URL/model validation, hint masking, `toString` redaction tests. |
| AI-03 | **Policy engine (pure).** `AiPolicy` (error → action table of §4.9.4), `ProviderHealth`, `CircuitBreaker`, `AiEligibility`, advisory `UsageCounters`; fake `Clock`. | AI-02 | NEW `ai/domain/*` + tests | Table test: every error kind × expected action; breaker open/half-open/close; cooldown to next local day; eligibility honours data class, enabled, key, test, limits. |
| AI-04 | **Rules + repositories.** `settings/ai` (carve-out + block), `aiProviders`, `aiProviderKeys` (§4.9.3), `permissionsKeys()` + `membersCanUseAi`; Firestore repositories (one listener on the AI screen, `get` for keys); mappers; contract fixtures; indexes (none expected: single-field `priority` order). | AI-01/02 | NEW `ai/data/*`, rules, rules tests, fixtures | Every transition has an allowed + denied test: admin ok; Household Manager ok **only** with the finance flag on; plain member denied write; key read per `membersCanUseAi`; non-https URL denied; activate without passing test denied; reorder cannot change other keys; unknown key/oversize denied; hard-delete of key allowed, of provider denied. Rules KB and headroom recorded. |
| AI-05 | **Transport + adapters + presets.** `AiTransport` port; `DirectHttpTransport` (`dart:io` `HttpClient`, https only, timeout, no redirects to other hosts; **only file opening sockets**); adapters Gemini (native), OpenAI-compatible (Groq/OpenRouter/OpenAI/custom), JSON mode where supported; error mapping to `AiError`; `assets/ai/provider_presets.v1.json` + `tools/validate_ai_presets.dart`; recorded-fixture contract tests (**no live calls in CI**); `FakeAiTransport`. Endpoint paths, auth headers, JSON modes and model-list endpoints `[VERIFY]` against each provider's current docs. | AI-02/03 | NEW `ai/data/*`, `assets/ai/*`, `ai_network_boundary_test.dart`; EDIT `pubspec.yaml` (asset line) | Boundary test fails if any other file opens a socket; every HTTP status maps to the table; 429 with `Retry-After`, 401, 404, 5xx, timeout, bad JSON covered; no key in any thrown message. |
| AI-05b | *(optional)* Anthropic adapter. | AI-05 | NEW adapter | Same contract suite. |
| AI-06 | **Gateway.** `AiGateway.run` per §4.9.4 with attempts list; device-local health + usage stores (`SharedPreferences`, per family, cleared on sign-out); `aiProvidersCacheProvider` (60 s keep-alive); `NoAi` outcome. | AI-03/04/05 | NEW `ai/domain/ai_gateway.dart`, `ai/data/local_*` | Scenario tests with `FakeAiTransport`: A fails → B answers; A 401 → marked misconfigured, B answers; 400 → no fallback; all fail → `NoAi`; inactive provider never called; order follows `priority`; no Firestore write per call. |
| AI-07 | **Providers screen.** List, reorder (drag + Move up/down + TalkBack actions), on/off switch, status chips, row ⋮ menu, add/edit sheet, key entry (obscured, write-only, Replace/Remove), data-use declaration, limits, remove; Family-settings tile; routes; gallery entries; ARB. | AI-04/06 | NEW `ai/presentation/*`; EDIT family tile list, `AppRoutes`, gallery, ARB | Reorder changes the order the gateway uses; a key is never shown after save; read-only banner without permission; bn/en; text scale 2.0; 48 dp. |
| AI-08 | **Test and activation.** `TestAiProvider` (server-required), single test, "Test the whole chain" sheet, activation gate (switch on ⇒ test first), `lastTest` write, edit-resets-test. | AI-06/07 | NEW use cases, `test_chain_sheet.dart` | Passing test enables the switch; failing test keeps it off with a localised reason; editing model/URL/key deactivates; offline shows "needs internet". |
| AI-09 | **AI settings.** `settings/ai` screen: global enable, enabled tasks, fallback on/off, cooldown/retry defaults, per-user daily cap, `allowClassB` (off, with warning), and the admin-only **"Who can use AI"** switch (`membersCanUseAi`) with the honest key-visibility sentence. | AI-04/07 | NEW `ai_settings_screen.dart` | Non-manager write denied; only admin changes who can use AI; defaults apply with an absent doc. |
| AI-10 | **Manager hints & health view.** Manager-only banner for `misconfigured`/quota/cooling providers; "rotate key" hint on the remove-member flow; Dashboard/Manage entry shows a count only when the viewer can manage. No new Home listener. | AI-07/09 | EDIT remove-member flow (minimal), presentation | Hint appears only to managers; census test unchanged. |
| AI-11 | *(optional)* **Usage counts.** `aiUsage/{yyyy-MM}` increment-only counters (calls, failures, per provider), shown to managers; labelled "advisory, not a billing figure". | AI-06 | NEW rules block + test | Counters can only grow; no content stored. |
| AI-12 | **AI platform test & security gate.** Hostile cases (invalid JSON, timeouts, 429, 401, all providers down, disabled, consent withdrawn), key never in logs/audit/exceptions/`toString`/exports, `CacheWipe` clears key cache and local stores, removed member loses read path, boundary test, leak scan, `docs/ai_security_review.md` with the honest limits. `aiProviders` stays `false` until you approve. | AI-07–10 | NEW `docs/ai_security_review.md`, tests | You approve flipping `FeatureFlags.aiProviders`. |

## 7. M-B — Meal AI features (after ML-31 and AI-12)

| ID | Step | Depends | Files | Done when |
|---|---|---|---|---|
| ML-41 | **Task catalogue & payload builder.** `AiTask` definitions (§4.10), per-task JSON schema, de-identifying payload builder that accepts **ids only**, claim filter, prompt templates as versioned data (bn/en), `taskVersion`. | AI-12, ML-31 | NEW `meals/ai/domain/*` | Payload tests prove no name, member id, profile field, restriction token or free text beyond the allowed typed wish reaches a payload. |
| ML-42 | **Meal response validator** on top of `AiResponseValidator`: ids resolve and are in the eligible set; unknown fields dropped; free text claim-filtered. | ML-41 | NEW validator + tests | Hostile fixtures ("ignore allergies", invented ingredient, nutrient numbers, disease claims) are rejected or neutralised. |
| ML-43 | **Explanations** (`meal.explain`) in bn/en; "AI-assisted" label; in-memory cache by (recipe, codes, language). | ML-42 | NEW use case + UI | Off ⇒ ARB reason text; provider down ⇒ ARB text, no error. |
| ML-44 | **Natural-language search** (`meal.query_parse`). A one-time hint "this text goes to your AI provider". | ML-42 | NEW use case + UI | Parsed filters can only narrow the result; safety unchanged. |
| ML-45 | **Week composition** (`meal.plan_compose`): AI orders the already-eligible ids; the engine re-scores and shows "AI suggestion" vs "engine order"; nothing is saved without a tap. | ML-42/29 | NEW use case + UI | S15: composed week never contains an excluded recipe even if the fake provider returns one. |
| ML-46 | **Recipe drafts & variations** (`meal.recipe_draft`) → `unverified` draft, derived allergens, manager review flow to promote. | ML-42/12 | NEW use case + review UI | An AI draft cannot enter a plan for restricted participants until promoted. |
| ML-47 | **Substitution candidates, shopping tidy, instruction polish.** Candidates go through ML-30; shopping tidy cannot change quantities. | ML-42/30/31 | NEW use cases + UI | Quantities identical before/after; substitutes re-validated. |
| ML-48 | **Meal AI test suite.** Scenarios S13 and S15–S24 (§8) with `FakeAiTransport` returning every error type, hostile output, consent withdrawn, offline; regression of S1–S14. `mealAi` stays `false` until you approve. | ML-43–47 | NEW `test/features/meals/ai/*` | Green; you approve enabling `mealAi`. |

---

## 8. Risks

| # | Risk | Mitigation |
|---|---|---|
| R-1 | Unpublished restrictions ⇒ false sense of safety | "checked X of Y"; "not shared" state; never say "safe". |
| R-2 | Wrong allergen data in seeds | Derived allergens only; validator; you review; unknown ⇒ `needsReview`; safety corpus (ML-26). |
| R-3 | Rules expression budget (F-7) | Small blocks, measured per step; string-regex token lists; never extend `choreOccurrences`. |
| R-4 | Dataset licences | ADR 0022 + `SOURCES.md` `[VERIFY]`; missing values stay missing. |
| R-5 | Module appears for existing families (F-4) | Compile-time flag + release gate. |
| R-6 | Private data outlives the account (F-16) | ML-36 eraser + ADR 0024. |
| R-7 | Health data in logs/audit/notifications | Closed vocabulary, leak scan (ML-37), generic notification text. |
| R-8 | Eating-disorder / minor risk | No shame streaks, no auto deficits, conservative presets, professional-help copy, no under-18 profiles, no meal points. |
| R-9 | Cross-feature coupling | Approval before importing; Bazar via providers only. |
| R-10 | Spark reads | Bundled catalogue, bounded month queries, one listener per screen, measured in ML-38. |
| **R-11** | **Large rules file: CLI publish failed with 409; more blocks make it worse** | Record KB per step; no dead helpers; owner publishes from the console; consider trimming comment blocks only with approval. |
| **R-12** | **API key visible to anyone the rules allow (§4.9.7)** | `membersCanUseAi` off by default; write-only UI; restricted/capped keys; rotation hint; later Blaze gateway. |
| **R-13** | **Provider terms/quotas/models change; free tiers may train on inputs** | Presets are data with `[VERIFY]`; mandatory data-use declaration; Class B blocked by default; nothing personal sent in v1. |
| **R-14** | **AI hallucination or hostile output** | Ids-only consumption, validator, engine re-check, `unverified` drafts, claim filter, AI-assisted label. |
| **R-15** | **Cost surprise** | Advisory counters + provider-side spending caps (the real limit); no hedged calls; tasks individually switchable. |
| **R-16** | **Slow or flaky network in Bangladesh** | Deterministic result first, AI as optional refinement; short timeouts; bounded retries; breaker; offline ⇒ engine only. |
| **R-17** | **Fallback loops / all providers failing** | Single pass through the ordered list, one extra pass only for `badResponse`; then deterministic. |
| **R-18** | Home listener census (13) | No Meal/AI listener on Home (ML-31b, AI-10). |
| R-19 | Scope creep | One step at a time; two separate flags. |
| R-20 | Signing secrets shared in a zip | Use `tools/make_upload_zip.ps1`; rotate `key.properties` passwords if the old zip left your machine. |

---

## 9. Acceptance matrix (all must pass before ML-40)

**Meal scenarios** (⚙ = automated)
- S1 ⚙ Family of four: A allergic to fish (published), B dislikes hilsha, C prefers vegetarian, D none. No fish recipe is suggested for a shared meal; with `considerDislikes=on/mild`, hilsha dishes rank lower for B's meals; C's preference does not make everyone vegetarian.
- S2 ⚙ Manager sets `considerDislikes=off`: ranking changes; **fish exclusion unchanged**.
- S3 ⚙ A member who published nothing: results show "not shared" and are labelled accordingly.
- S4 ⚙ Every member sees others' dislikes/avoid tokens, never reasons, BMI, notes.
- S5 ⚙ Admin attempts to read another member's profile/tracking: denied by rules **and** absent from all providers.
- S6 ⚙ Personal user enters height/weight/goal: BMI with limitation text; no aggressive target; no medical claim.
- S7 ⚙ "Vegetables ≥ X g and protein ≥ Y g per lunch serving": ranking and per-recipe fit reflect it, with coverage for unknowns.
- S8 ⚙ Missing sodium ⇒ unknown/partial coverage, not 0.
- S9 ⚙ A substitute adding an avoided token is rejected; an accepted one recalculates safety, nutrition, cost.
- S10 ⚙ Planned but unlogged meal ⇒ not counted as eaten; "ate something else" logs without rewriting the plan.
- S11 Offline: create log/slot/preference, reconnect ⇒ one document each.
- S12 ⚙ No safe recipe ⇒ explicit "no safe match", restrictions not relaxed.
- S13 ⚙ Everything works with `aiProviders=false` and `mealAi=false`, and with the gateway fake returning every error type.
- S14 ⚙ Regression: Bazar, Chores, auth, dashboard, notification suites unchanged and green; Home census still the documented number.

**AI Hub and Meal AI scenarios**
- S15 ⚙ Fake provider returns a fish recipe id for a fish-allergic participant: it is **never** shown or saved (not in the eligible set).
- S16 ⚙ Providers [A, B, C]: A returns 429 → B answers; A 401 → A marked `Key rejected`, B answers; B 400 → **no** fallback, deterministic result; all fail → deterministic, no error banner.
- S17 ⚙ Reorder (drag, Move up/down, TalkBack action) changes the order the gateway uses; priorities stay contiguous; one batch.
- S18 ⚙ An inactive provider is never called; activating a provider without a passing test is impossible in the UI **and** denied by rules; editing model/URL/key deactivates it.
- S19 ⚙ Plain member: cannot write any AI document; cannot read keys while `membersCanUseAi` is off; with it on can read keys and use AI; Household Manager manages providers only while `moderatorManagesFinance` is on; only admin changes `membersCanUseAi`.
- S20 ⚙ The key is never displayed after saving, never in logs, audit, activity, exceptions, `toString`, exports; sign-out clears the cache and local health store.
- S21 ⚙ Class B payload to a provider with `trainsOnInput` yes/unknown is refused; `allowClassB` is off by default; no v1 payload contains any member data (payload tests).
- S22 ⚙ Hostile model output ("ignore allergies", invented ingredient, nutrient numbers, "cures diabetes") is rejected or neutralised; AI draft recipe is `unverified` and cannot enter a restricted plan.
- S23 ⚙ "Test the whole chain" shows each provider's result in order and records `lastTest` without content; offline shows "needs internet".
- S24 ⚙ Shopping tidy never changes a quantity; week composition never changes safety, nutrition or cost figures.

**Checklist:** Meal and AI rules tests green; rules KB and headroom recorded; leak scan green; no file > 300 lines; no hard-coded strings/colours; bn+en and light+dark reviewed; Android device run incl. poor network; read budget documented; `ai_network_boundary_test` green; owner sign-off.

---

## 10. Release sequencing

- **R1 (safe core, no AI): ML-01 → ML-31b.** Catalogue, recipes, preferences, private profile, family policy, deterministic engine, plans, shopping, dashboard card. `AI-01…AI-04` may run in parallel from the moment ML-02 is approved.
- **R2 (AI Hub): AI-01 → AI-12.** Providers, fallback, test, reorder, activate, settings. Flag `aiProviders` on only after AI-12 approval. Useful on its own (also unlocks Ask AI later).
- **R3 (Meal AI): ML-41 → ML-48.** One task per step; each task has its own switch in `settings/ai.enabledTasks`.
- **R4 (tracking and quality): ML-32 → ML-39**, then **ML-40** gate. R1 + R2 + R3 can ship before R4 if you prefer; tracking is the highest-privacy feature and is allowed to come last.
A smaller safe release beats a large recommender with incomplete allergen data.

---

## Appendix A — What changed from v2

1. Re-audited against the new archive: rules 3,320 lines, combined emulator result 673/33, **CLI rules publish 409**, Home census 13, Phase 4 permissions, Household Manager shape, generic settings carve-outs, packages, missing upload docs, zip hygiene.
2. **AI promoted from "deferred phase" to a first-class, flag-gated platform**: module-neutral AI Hub with provider add / reorder / test / activate / fallback / health / limits, managed by admin and Household Manager (D-AI-1…13, §4.9, M-A).
3. **Honest key-storage design for Spark** (separate key document, write-only UI, `membersCanUseAi`, rotation hints, later Blaze gateway) instead of the old "impossible" verdict.
4. Meal AI tasks defined with a hard rule: **AI sees only ids that already survived the safety filter and its output re-enters the engine** (§3.3, §4.10, M-B).
5. New steps: ML-31b (dashboard card), AI-01…AI-12, ML-41…ML-48; ML-35 now uses `DeliveryPolicy`; ML-01 records rules size; ML-37 leak scan covers keys/prompts.
6. New risks R-11…R-20, scenarios S15–S24, rules 88–97, ADR 0025–0026.
7. Release sequencing split into R1–R4 so the AI Hub can ship independently.

## Appendix B — Proposed `CLAUDE.md` additions (applied at ML-02 **only with your approval**)

78. Meal recommendation, nutrition, season, affordability and shopping logic are pure Dart engines; widgets never compute them.
79. A hard restriction (allergy, medicalAvoid, intolerance, religiousEthical, hard-marked strongDislike) is excluded in the safety stage; no later stage, setting or AI output may re-admit the recipe.
80. Nutrient, price and season values are nullable; unknown is never zero; every value has source/version/date.
81. Private meal data lives only under `users/{uid}/meal*`; no admin path; never in audit, activity, notifications, logs, exports or family-visible documents (extends rules 64, 77).
82. Meal audit events carry no health data; the vocabulary is closed in Dart and rules.
83. Catalogue and recipe seeds are versioned assets validated by `tools/validate_meal_seed.dart`; no food list in widgets.
84. Plan slots use deterministic ids `{yyyyMMdd}_{slotKey}` and `rev` concurrency; a confirmed slot is never overwritten by regeneration.
85. A plan never marks a meal as eaten; tracking is a separate, explicit, private action.
86. AI is optional, validated, never receives Class C data, never sets safety, nutrition or price, and is off when its flag is false.
87. Meal rules blocks are small and one-validator-per-transition; every rules step records expression headroom and `firestore.rules` size.
88. AI calls go only through `AiGateway`; widgets and use cases never open a socket. Only `lib/features/ai/data/direct_http_transport.dart` may (enforced by `ai_network_boundary_test`).
89. Providers are tried by ascending `priority`; fallback decisions come only from the pure `AiPolicy`; an `inactive` provider is never called; the deterministic engine is always the last step.
90. A provider may be active only with a passing test; editing its kind, preset, base URL, model or key resets the test and deactivates it.
91. API keys live only in `aiProviderKeys/{id}`; the UI never shows a saved key; keys never appear in logs, audit, activity, exceptions, `toString`, exports or analytics; key documents are hard-deletable (ADR 0026).
92. Providers are managed only by `Permission.manageAiProviders` (admin, or Household Manager while `moderatorManagesFinance`); who may use AI is `settings/permissions.membersCanUseAi`, admin-only, default false; rules and UI read the same switch.
93. Every AI payload is built by a de-identifying builder that accepts ids only; Class C never leaves the device; Class B needs `allowClassB`, member consent and a provider with `trainsOnInput: no`.
94. AI output is untrusted: schema-validated, ids resolved in the catalogue and in the eligible set, free text claim-filtered, nutrition/price/safety recomputed by the engine; AI recipes are `unverified` drafts.
95. Provider endpoints, default models, docs links and data-use hints are data in `assets/ai/`; no model name, URL or quota is a Dart constant.
96. AI health, cooldown and usage counters are device-local; an ordinary AI call writes nothing to Firestore. Limits are advisory and labelled so.
97. AI results are labelled "AI-assisted", dismissible, and never applied without a human tap; with AI off or failing, every screen shows the deterministic result without an error banner.

## Appendix C — Implementation prompt (paste for each step)

```text
You are implementing ONE step of docs/MEAL_MODULE_ROADMAP.md in the Family Hub repository.
Step id: <ML-xx or AI-xx>.

Before coding:
1. Read CLAUDE.md, AGENTS.md, docs/new_collection_checklist.md and the step card, §3, §4 and Appendix B of the roadmap.
2. List every file you will create or edit. Edit only files named in the step or in roadmap §1.5. Add no package that is not named.
3. State assumptions in one line each; ask only if a wrong guess would be expensive.

While coding:
- Pure engines in domain/; widgets never compute meal, safety, nutrition, price or AI-policy results.
- No hard-coded strings (bn + en ARB keys in BOTH ARBs and the 3 generated files), no raw colours, no file over 300 lines, bounded queries, one listener per screen.
- Rules: small match blocks, one validator per transition, one allowed + one denied test per rule, contract fixtures.
- Never log, store or display an API key, a prompt, a response, or any health value.
- AI output is untrusted: follow §3.3, §3.5 and §4.9.6.

Finish with: dart format ., flutter analyze (zero issues), flutter test --exclude-tags golden,
and the rules emulator command if rules changed (report pass/fail counts, expression headroom, firestore.rules size in KB).
Report: files changed, how to verify, assumptions. Then STOP and wait for review.
```

## Appendix D — Sources

- Gemini API Additional Terms of Service (unpaid vs paid data use; read 2026-11-12): https://ai.google.dev/gemini-api/terms_preview `[VERIFY again at AI-05]`
- Gemini API, Groq, OpenRouter, OpenAI developer documentation for endpoints, auth headers, JSON modes, model-list endpoints, rate-limit headers and data-use terms: official docs of each provider `[VERIFY at AI-05; record the read date in assets/ai/SOURCES.md]`
- Food Composition Table for Bangladesh (2013), listed by FAO/INFOODS: https://www.fao.org/food-composition/tables-and-databases/detail/(country--date)-title-1/en `[VERIFY licence and redistribution]`
- Firebase CLI rules-release 409: https://github.com/firebase/firebase-tools/issues/10819 (as cited in `firebase/README.md`)
- Repository evidence read in `android.zip`: `CLAUDE.md`, `AGENTS.md`, `lib/app/feature_flags.dart`, `lib/modules/*`, `lib/core/permissions/*`, `lib/core/notifications/domain/*`, `firebase/firestore.rules`, `firebase/README.md`, `docs/phase5_contract.md`, `docs/QUOTA_AUDIT.md`, `docs/new_collection_checklist.md`, `docs/decisions/0020`, `pubspec.yaml`.

## Appendix E — Lean upload zip (PowerShell)

Save `tools/make_upload_zip.ps1` (delivered with this roadmap) and run from the repo root:

```powershell
# full lean zip (to your Desktop)
powershell -ExecutionPolicy Bypass -File .\tools\make_upload_zip.ps1

# full zip + a changes-only zip against the last commit (uncommitted + untracked files)
powershell -ExecutionPolicy Bypass -File .\tools\make_upload_zip.ps1 -Changes

# changes since another point
powershell -ExecutionPolicy Bypass -File .\tools\make_upload_zip.ps1 -Changes -Base HEAD~3
```

It keeps `lib`, `test`, `firebase` (rules, rules tests), `docs`, `tool`, `tools`, `pubspec.*`, `CLAUDE.md`, `AGENTS.md`, analysis/l10n config, the Android manifest and Gradle build files, and data assets (`assets/meals`, `assets/ai`). It leaves out `android/key.properties`, `google-services.json`, keystores, `.env`, `.gradle`, `build/`, `node_modules`, fonts/icons/images, iOS, golden PNGs, logs and (unless `-IncludeGenerated`) the machine-generated l10n Dart files. It refuses to build if it finds a private-key pattern in a file it would include.
