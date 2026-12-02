using CairoMakie
using TDAmapper
using TDAmapper.ImageCovers: R1Cover
using TDAmapper.IntervalCovers: Uniform
using TDAmapper.Refiners: DBscan, refine_cover
using TDAmapper.Graphs: edges, src, dst

angles = range(0, 2π; length=121)[1:end-1]
X = EuclideanSpace([[cos(t), sin(t)] for t in angles])
cover = R1Cover(first.(X), Uniform(length=8, expansion=0.4))
refiner = DBscan(radius=0.15)
mapper_result = classical_mapper(X, cover, refiner)
memberships = mapper_result.C
centers = [sum(X[i] for i in ids) / length(ids) for ids in memberships]
pullback = make_cover(cover)[4]
highlighted = refine_cover(X, [pullback], refiner)
@assert length(highlighted) == 2
@assert length(edges(mapper_result.g)) == length(memberships)

paper = "#fbf9fe"
violet = "#5f4899"
green = "#15796c"
fig = Figure(size=(790, 345), fontsize=17, backgroundcolor=paper)
input = Axis(fig[1, 1]; title="One interval selects two arcs", xlabel="Filter value x",
    ylabel="Original coordinate y", aspect=DataAspect(), backgroundcolor=paper)
scatter!(input, first.(X), last.(X); color="#c4b8d4", markersize=7)
lo, hi = extrema(first.(X[pullback]))
vspan!(input, lo, hi; color=(violet, 0.10))
for ids in highlighted
    scatter!(input, first.(X[ids]), last.(X[ids]);
        color=last(X[first(ids)]) >= 0 ? violet : green, markersize=9)
end

nerve = Axis(fig[1, 2]; title="Refined groups form the Mapper graph",
    xlabel="Mean x of each group", ylabel="Mean y", aspect=DataAspect(), backgroundcolor=paper)
segments = [Point2f(centers[v]...) for e in edges(mapper_result.g) for v in (src(e), dst(e))]
linesegments!(nerve, segments; color="#867396", linewidth=2.2)
node_colors = [
    ids in highlighted ? (last(center) >= 0 ? violet : green) : "#a592be"
    for (center, ids) in zip(centers, memberships)
]
scatter!(nerve, first.(centers), last.(centers); color=node_colors,
    markersize=6 .+ 3 .* sqrt.(length.(memberships)), strokecolor=paper, strokewidth=1.5)

for ax in (input, nerve)
    limits!(ax, -1.15, 1.15, -1.15, 1.15)
    hidespines!(ax, :t, :r)
end
save(joinpath(@__DIR__, "src", "assets", "circle-mapper.png"), fig; px_per_unit=1.5)
