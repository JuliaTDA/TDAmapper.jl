using TDAmapper
using TDAmapper: Interval
using TDAmapper.ImageCovers: R1Cover
using TDAmapper.IntervalCovers: ManualCover
using TDAmapper.Nerves: MinCountNerve, SimpleNerve
using TDAmapper.Refiners: Trivial
using Graphs: connected_components, edges, has_edge, nv

# Horizontal station positions along a synthetic coastal transect are sampled
# unevenly to expose how a shared-count rule treats sparse overlap.
distance = [0.0, 0.4, 0.9, 1.4, 1.9, 2.4, 2.7, 3.5, 4.6, 5.1, 5.7,
            6.1, 6.3, 6.5, 6.7, 6.9, 7.3, 7.7, 8.3, 9.1, 9.7, 10.0]
intervals = [Interval(0.0, 4.0), Interval(3.0, 7.0), Interval(6.0, 10.0)]
stations = EuclideanSpace([[d] for d in distance])
cover = R1Cover(distance, ManualCover(intervals))

# Each interval supplies one node. Only the edge rule changes.
simple = classical_mapper(stations, cover, Trivial(), SimpleNerve())
strict = classical_mapper(stations, cover, Trivial(), MinCountNerve(2))
@assert simple.C == strict.C
@assert nv(simple.g) == nv(strict.g) == 3

witnesses = Dict((e.src, e.dst) => intersect(simple.C[e.src], simple.C[e.dst])
                 for e in edges(simple.g))
@assert length(witnesses[(1, 2)]) == 1
@assert length(witnesses[(2, 3)]) == 5
@assert !has_edge(strict.g, 1, 2) && has_edge(strict.g, 2, 3)
@assert length(connected_components(simple.g)) == 1
@assert length(connected_components(strict.g)) == 2
