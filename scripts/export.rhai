let context = deploy::provider_context();

deploy::provider_report(#{
    schema: "effigy.deploy-provider.report.v1",
    phase: "export",
    provider: "railway",
    status: "planned",
    checks: [],
    warnings: ["Railway export is currently served by Effigy core compatibility code."],
    blockers: [],
    files: [],
})
