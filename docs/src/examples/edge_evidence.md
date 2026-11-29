# Which observations hold a Mapper edge together?

![Twenty-two coastal station positions and three overlapping windows. One station lies in the first overlap and five in the second. Requiring at least two shared stations removes the first edge and keeps the second.](../assets/edge-evidence.png)

Suppose stations lie along a coastal transect and you group them with three
overlapping windows. Both adjacent pairs overlap in the coordinate range,
but the sampling is uneven. **Which links in the graph have more than one
observation behind them?**

## Fix the groups before changing the edge rule

Use the station distance as the filter, with closed windows `[0, 4]`,
`[3, 7]`, and `[6, 10]) in kilometres. `Trivial()` keeps one group per
window so we can isolate the effect of the nerve strategy. Run the
[complete Julia example](https://github.com/JuliaTDA/TDAmapper.jl/blob/main/docs/src/examples/edge_evidence.jl), or use the following core calls
with its dataset and imports.

```julia
cover = R1Cover(distance, ManualCover(intervals))
simple = classical_mapper(stations, cover, Trivial(), SimpleNerve())
strict = classical_mapper(stations, cover, Trivial(), MinCountNerve(2))
```

```@example stations
include(joinpath(pwd(), "edge_evidence.jl")) # hide
(node_sizes=length.(simple.C), same_members=isequal(simple.C, strict.C),
 simple_components=length(connected_components(simple.g)),
 strict_components=length(connected_components(strict.g)))
```

## Recover the observations behind an edge

`M.C[i]` is the original row index vector for node `i`. Intersect two such
vectors for the observations that witness the edge, then index the data
with those IDs.

```@example stations
function audit_edge(left, right)
    ids = intersect(simple.C[left], simple.C[right])
    (; shared_ids=ids, shared_km=distance[ids], kept=has_edge(strict.g, left, right))
end

(edge_1_to_2=audit_edge(1, 2), edge_2_to_3=audit_edge(2, 3))
```

The link between windows 1 and 2 comes from the station at 3.5 km.
`MinCountNerve(2)` removes it and leaves window 1 as a separate component.
The five stations that support the second link remain shared under either rule.
The split describes how this particular sample meets the chosen overlap
criterion. A survey with different station density can give a different
edge count for the same windows.

If you want the threshold to scale with group size, try
`PercentageNerve(p, :and)` or `PercentageNerve(p, :or)`. The first compares the
common stations with both group sizes and the second accepts the fraction
for either group. Compare the same memberships before varying the cover or
refiner. [Strategies and multivariate filters](@ref) documents the overlap rules.
[Parameter selection and troubleshooting](@ref) shows how to vary the other
parts of the pipeline.

To regenerate the figure, run `julia --project=path/to/plotting-env
docs/render_edge_evidence.jl` from the package checkout. The plotting
environment needs TDAmapper, Graphs and CairoMakie. The audit itself runs
with the standard documentation environment.
