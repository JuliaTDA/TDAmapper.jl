using Pkg

Pkg.activate(@__DIR__)
workspace = dirname(dirname(@__DIR__))
packages = ["MetricSpaces.jl", "TDAPersistenceDiagrams.jl", "TDARipserer.jl",
    "TDAplots.jl", "TDAmapper.jl"]
paths = joinpath.(workspace, packages)
for path in paths
    isfile(joinpath(path, "Project.toml")) || error("Missing local package at $path")
end
cd(@__DIR__) do
    Pkg.develop([PackageSpec(path=relpath(path, @__DIR__)) for path in paths])
end
Pkg.instantiate()
