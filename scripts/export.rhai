let context = deploy::provider_context();
let model = context.model;
let export_path = context.export_path;
let plan = context.plan;

let files = [];
let warnings = [];
let report_services = [];
let required_resources = [];
let required_variables = [];
let required_domains = [];

// Collect model warnings for report.json
let report_warnings = model.warnings;
for service in model.services {
    for warning in service.warnings {
        report_warnings.push(warning);
    }
}

// Backing services
for bs in model.backing_services {
    if bs.kind == "postgres" {
        required_resources.push(#{
            kind: "postgres",
            name: bs.name,
            required: bs.required,
            consumers: bs.consumers,
            action: "create_or_attach_provider_service",
            notes: "Create or attach a Railway Postgres service before wiring DATABASE_URL",
        });
    } else {
        throw("railway export does not support backing service kind `" + bs.kind + "` yet");
    }
}

// Services
for service in model.services {
    if service.volumes.len() > 0 {
        throw("railway export does not support persistent app volumes yet (`" + service.name + "`)");
    }

    let build = service.build;
    if build == () {
        throw("railway export requires build metadata for `" + service.name + "`");
    }

    let config = #{};
    let deploy = #{};

    if service.role == "static" {
        let output = service.output;
        if output == () {
            throw("railway export requires static output metadata for `" + service.name + "`");
        }
        if output.fallback == () {
            throw("railway export requires static fallback metadata for `" + service.name + "`");
        }
        config.build = #{ builder: "RAILPACK", buildCommand: build.command };
    } else if service.role == "web" {
        let start = service.start;
        if start == () {
            throw("railway export requires start metadata for `" + service.name + "`");
        }
        config.build = #{ builder: "RAILPACK", buildCommand: build.command };
        deploy.startCommand = start.command;
        if service.release != () {
            deploy.preDeployCommand = service.release.command;
        }
        if service.health != () {
            deploy.healthcheckPath = service.health.path;
        }
        deploy.healthcheckTimeout = 100;
        deploy.restartPolicyType = "ON_FAILURE";
        deploy.restartPolicyMaxRetries = 10;
    } else if service.role == "worker" {
        let start = service.start;
        if start == () {
            throw("railway export requires start metadata for `" + service.name + "`");
        }
        config.build = #{ builder: "RAILPACK", buildCommand: build.command };
        deploy.startCommand = start.command;
        deploy.restartPolicyType = "ON_FAILURE";
        deploy.restartPolicyMaxRetries = 10;
    } else if service.role == "cron" {
        throw("railway export does not support `cron` services yet");
    } else {
        throw("railway export does not support service role `" + service.role + "` yet");
    }

    config.deploy = deploy;

    let relative_path = "services/" + service.name + "/railway.toml";
    let full_path = export_path + "/" + relative_path;

    if !plan {
        let toml_str = toml::stringify(config);
        fs::write_file(full_path, toml_str);
    }

    files.push(relative_path);

    let operator_steps = [];
    if service.domains.len() > 0 {
        operator_steps.push("attach public domains in Railway");
    }
    let has_db_url = false;
    let has_other_secrets = false;
    for secret_ref in service.secret_refs {
        if secret_ref == "DATABASE_URL" {
            has_db_url = true;
        } else {
            has_other_secrets = true;
        }
    }
    if has_db_url {
        operator_steps.push("wire DATABASE_URL from the Railway Postgres service");
    }
    if has_other_secrets {
        operator_steps.push("set remaining secret values in Railway variables");
    }

    let rs = #{
        name: service.name,
        role: service.role,
        source_root: service.source_root,
        config_path: relative_path,
        domains: service.domains,
        operator_steps: operator_steps,
    };
    if service.start != () {
        rs.start_command = service.start.command;
    }
    report_services.push(rs);

    for secret_ref in service.secret_refs {
        let notes = if secret_ref == "DATABASE_URL" {
            "Wire this from the attached Railway Postgres service using a service variable or reference variable"
        } else {
            "Set this in Railway service variables; Effigy does not emit secret values"
        };
        let rv = #{
            service: service.name,
            name: secret_ref,
            source: if secret_ref == "DATABASE_URL" { "provider_reference" } else { "operator_secret" },
            required: true,
            notes: notes,
        };
        required_variables.push(rv);
    }

    if service.domains.len() > 0 {
        required_domains.push(#{
            service: service.name,
            hosts: service.domains,
            action: "attach_public_domains_in_railway",
        });
    }
}

// Build report
let report = #{
    schema: "effigy.deploy.export.railway.report.v1",
    schema_version: 1,
    app_name: model.app.name,
    path: export_path,
    services: report_services,
    required_resources: required_resources,
    required_variables: required_variables,
    required_domains: required_domains,
    warnings: report_warnings,
};

if !plan {
    let report_json = json::stringify(report);
    fs::write_file(export_path + "/report.json", report_json);
}
files.push("report.json");

deploy::provider_report(#{
    schema: "effigy.deploy-provider.report.v1",
    phase: "export",
    provider: "railway",
    status: "planned",
    checks: [],
    warnings: [],
    blockers: [],
    files: files,
})
