using TDAmapper
using Documenter

DocMeta.setdocmeta!(TDAmapper, :DocTestSetup, :(using TDAmapper); recursive=true)

include("site.jl")

repo = "github.com/JuliaTDA/TDAmapper.jl"
branch = "main"
publish = get(ENV, "CI", "false") == "true" || get(ENV, "JULIATDA_DOCS_DEPLOY", "false") == "true"
previews = true
format = julia_tda_format(repo, branch, "Build Mapper and Ball Mapper graphs. Trace their nodes, branches and edges back to the observations they summarize."; publish, previews)

makedocs(;
    root=@__DIR__,
    checkdocs = :exports,
    modules = [TDAmapper],
    authors = "Guilherme Vituri <56522687+vituri@users.noreply.github.com> and contributors",
    sitename = "TDAmapper.jl",
    format,
    pages = [
        "Home" => "index.md",
        "Getting started" => "getting_started.md",
        "The algorithms" => [
            "Mapper" => "mapper.md",
            "BallMapper" => "ballmapper.md",
            "Strategies and multivariate filters" => "strategies.md",
            "Custom strategies" => "generalization.md",
            "Differentiable Mapper" => "differentiable.md",
            "Nonlinear filters" => "neural_filters.md",
        ],
        "Tables and node interpretation" => "tables.md",
        "Parameter selection" => "parameters.md",
        "Examples" => [
            "Audit the evidence for an edge" => "examples/edge_evidence.md",
            "Diabetes Dataset" => "examples/diabetes.md",
        ],
        "API Reference" => "api.md",
    ],
    warnonly = [:missing_docs, :cross_references],
)

build = joinpath(@__DIR__, "build")
finish_julia_tda_docs(build)

if format.deploy_decision.all_ok
    DocumenterVitepress.deploydocs(; root=@__DIR__, repo, target=build, devbranch=branch, push_preview=previews)
end
