function source_files(source_directory::AbstractString)
    files = String[]
    for (directory, _, names) in walkdir(source_directory)
        for name in names
            endswith(name, ".jl") && push!(files, joinpath(directory, name))
        end
    end
    sort!(files)
    return files
end

function layering_violations(source_directory::AbstractString)
    violations = String[]
    for file in source_files(source_directory)
        for (line_number, line) in enumerate(eachline(file))
            code = first(split(line, '#'; limit=2))
            is_import = occursin(r"^\s*(using|import)\b"i, code)
            names_external_module = occursin(r"\b(Oscar|GAP)\b"i, code)
            uses_external_namespace = occursin(r"\b(Oscar|GAP)\s*\."i, code)
            if (is_import && names_external_module) || uses_external_namespace
                relative_file = relpath(file, source_directory)
                push!(violations, "$relative_file:$line_number: $(strip(line))")
            end
        end
    end
    return violations
end

function gap_boundary_violations(
    project_root::AbstractString,
    allowed_directory::AbstractString,
)
    violations = String[]
    allowed = normpath(allowed_directory)
    for directory in (joinpath(project_root, "src"), joinpath(project_root, "ext"), joinpath(project_root, "test"))
        isdir(directory) || continue
        for file in source_files(directory)
            normalized = normpath(file)
            relative_to_allowed = relpath(normalized, allowed)
            first(splitpath(relative_to_allowed)) == ".." || continue
            for (line_number, line) in enumerate(eachline(file))
                if occursin("LowIndexSubgroupsFpGroup", line) ||
                   occursin(r"\bGAPInfo\b", line) ||
                   occursin(r"\bQUIT_GAP\b", line)
                    relative_file = relpath(file, project_root)
                    push!(violations, "$relative_file:$line_number: $(strip(line))")
                end
            end
        end
    end
    return violations
end

function extension_gap_violations(extension_directory::AbstractString)
    violations = String[]
    isdir(extension_directory) || return violations
    for file in source_files(extension_directory)
        for (line_number, line) in enumerate(eachline(file))
            code = first(split(line, '#'; limit=2))
            if occursin(r"\bGAP\s*\."i, code) ||
               occursin(r"^\s*(using|import).*\bGAP\b"i, code) ||
               occursin("LowIndexSubgroupsFpGroup", code)
                relative_file = relpath(file, extension_directory)
                push!(violations, "$relative_file:$line_number: $(strip(line))")
            end
        end
    end
    return violations
end

project_root = normpath(joinpath(@__DIR__, ".."))
source_directory = joinpath(project_root, "src")
violations = layering_violations(source_directory)
append!(
    violations,
    extension_gap_violations(joinpath(project_root, "ext")),
)
append!(
    violations,
    gap_boundary_violations(
        project_root,
        joinpath(project_root, "test", "gap_oracle"),
    ),
)

if !isempty(violations)
    details = join(("  " * violation for violation in violations), "\n")
    error("package layering boundary violations:\n$details")
end

println(
    "Layering check passed: src/ is pure Julia, ext/ has no GAP search, " *
    "and GAP low-index calls are confined to test/gap_oracle/.",
)
