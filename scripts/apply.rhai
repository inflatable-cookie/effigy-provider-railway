let context = deploy::provider_context();

deploy::provider_report(#{
    schema: "effigy.deploy-provider.report.v1",
    phase: "apply",
    provider: "railway",
    status: "blocked",
    checks: [],
    warnings: [],
    blockers: ["Railway apply is intentionally unavailable until the provider package has live CLI support and core Effigy passes explicit mutation approval."],
    files: [],
})
