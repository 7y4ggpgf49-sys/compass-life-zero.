# Compass 5.0: phases 21–30

Free-first, local-encrypted upgrade. All ten requested phases received code. Conditional features require separate configuration and testing; no model was downloaded, host started, paid provider activated, or private data transferred as part of this release.

| Phase | What was implemented | Boundary |
|---|---|---|
| 21. Local language model | Owner-authenticated, explicit-consent private chat endpoint to an administrator-configured offline Ollama daemon. Reviewed excerpts and typed question only; no tools or fallback. | Model installation/hardware and a reachable trusted HTTPS backend required. Tests use simulated model responses. The daemon must be configured to disable cloud features. |
| 22. Semantic memory | Actual optional batched embedding inference and cosine ranking for explicitly selected excerpts, plus offline rule-based related-word recall over real memories and lessons. | Embeddings require a configured model. Offline expansion uses a small term list, not neural semantics. No automatic vault upload or vector storage. |
| 23. Goal management | Measured goal checkpoint proposals from current target, progress and date; approval creates local tasks, rejects stale previews and skips duplicates. | Does not invent progress, change goals or autonomously execute consequential actions. |
| 24. Multimodal | Local supported text/PDF/DOCX/XLSX extraction with exact passage lookup, bounded photo preview and tonal sampling, optional local vision critique. | No OCR or full document layout recognition. Vision requires a compatible offline model and explicit compressed JPEG approval. |
| 25. Internet intelligence | Claim evidence worksheet across saved public source links, reviewed user quotations and support/contradiction/unclear assessments. Existing source-change monitoring remains. | User assessments and source counts are not independent truth verification. No unrestricted web crawler. |
| 26. Agent collaboration | Additional local reviewer reads three actual worker handoffs, then final coordinator synthesizes four reports. Validated dependency order and existing retry/resume. | Deterministic specialist reports, not unrestricted model-driven negotiation or external actions. |
| 27. Learning | Encrypted spaced practice deck, reveal-and-grade interactions, measured self-assessment and next review dates. Offline related-note recall. | No psychological profiling or model training. Self-assessed recall only. |
| 28. Business and photography | Encrypted shoot projects, editable shot lists, completion status and itemized labor/expenses/markup quote in cents, explicit text export. | Estimate only; no invoicing, publication, payment or tax calculation. |
| 29. Cross-device sync | Read-only decrypted comparison of local and encrypted cloud revision, changed/local-only/cloud-only counts and duplicate-ID detection across selected collections. Existing revision-guarded upload/restore retained. | Requires cloud-enabled backend and unlocked recovery key; no autonomous merge or off-device sync enabled. Other fields may also differ. |
| 30. Testing/security | New backup schema checks, bounded model input/output, fixed loopback endpoints, permission gating, no paid fallback, encrypted persistence tests and versioned offline shell. | Not an independent security audit. Native signing and configured live integrations remain separate. |

## Free local model setup (optional)

Use a **trusted computer** with sufficient resources, Ollama installed, and the Compass backend on the same computer/network namespace. The frontend must be configured with a trusted HTTPS backend and owner token. Do not expose Ollama directly to the public internet. The backend model gateway always talks to loopback port 11434, never to a client-provided address.

1. Configure and restart Ollama in local-only mode (official instructions: https://docs.ollama.com/faq). Disable the daemon's cloud features with OLLAMA_NO_CLOUD=1 and verify that the daemon reports cloud disabled. The backend cannot independently prove how its administrator configured the daemon.
2. Install suitable local language, embedding and/or vision models for your available hardware. Model weights and compute are not hosted by GitHub Pages.
3. Set ENABLE_PRIVATE_LOCAL_MODEL=true and OLLAMA_OFFLINE_CONFIRMED=true only after confirming the actual daemon is offline. Set OLLAMA_MODEL, OLLAMA_EMBED_MODEL, and OLLAMA_VISION_MODEL to the appropriate installed model names. Each capability remains off when its configured name is absent or invalid. No paid provider is needed for these routes.
4. Connect Compass to that private backend and refresh its status. Studio > Intelligence > Model shows configured capabilities. Review each input before sending. The model output is read-only and does not automatically enter memory or execute commands.

The local model returns generated text or ranks actual embedding vectors. Vision sends a resized, recompressed JPEG only after explicit confirmation; source file and original metadata are not transmitted. Model outputs can be wrong.

## Verification
Run `node tests/browser-check.mjs`, then backend `npm run check && npm test`. The Pages pipeline tests real Chromium focus planning, model excerpt consent with a mocked provider, shoot checklists, document passage lookup, practice, offline encrypted reload and the existing workflows. This does not test installed model weights, signed iPhone hardware, banking, cloud infrastructure or an always-on service.
