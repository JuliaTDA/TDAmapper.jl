"""
    SimpleNerve

A basic nerve implementation that computes the 1-dimensional nerve of a covering.

The `SimpleNerve` struct represents the standard nerve construction for mapper algorithms,
where two elements of the covering are connected by an edge if their intersection is non-empty.

# See Also
- [`make_graph`](@ref): Constructs the nerve graph from a covering
- [`AbstractNerve`](@ref): Parent abstract type
"""
struct SimpleNerve <: AbstractNerve end

"""
    make_graph(X::MetricSpace, cover::Covering, N::SimpleNerve) -> Graph

Construct the 1-dimensional nerve graph of a covering using the SimpleNerve algorithm.

# Arguments
- `X::MetricSpace`: The metric space containing the data points
- `cover::Covering`: A covering of the metric space as a vector of index vectors
- `N::SimpleNerve`: The nerve algorithm instance

# Returns
- `Graph`: A graph where vertices correspond to cover elements and edges connect
  overlapping cover elements

# Description
This function implements the classical nerve construction: two cover elements are
connected by an edge if and only if their intersection is non-empty. This creates
the 1-skeleton of the nerve complex.

Point memberships identify overlapping cover elements.

# Examples
```julia
using TDAmapper, TDAmapper.Nerves
X = EuclideanSpace([[1.0, 2.0], [3.0, 4.0], [2.0, 3.0]])
cover = [[1, 3], [2, 3]]  # Two overlapping clusters
nerve = SimpleNerve()
graph = make_graph(X, cover, nerve)
```
"""
function make_graph(X::MetricSpace, cover::Covering, N::SimpleNerve)
    npoints = length(X)
    total = sum(length, cover; init=0)
    if 0 < npoints <= total < typemax(Int32) && length(cover) <= typemax(Int32)
        graph = _one_pass_simple_nerve(cover, npoints, total)
        graph === nothing || return graph
    end
    return _overlap_graph((count, _, _) -> count > 0, cover)
end

function _one_pass_simple_nerve(cover, npoints, total)
    graph = SimpleGraph(length(cover))
    heads = zeros(Int32, npoints)
    seen = zeros(Int32, length(cover))
    # A point with one membership stores the set directly. Later sets append
    # a link whose negative index distinguishes it from a set identifier.
    links = NTuple{2,Int32}[]
    sizehint!(links, min(total - npoints, npoints))
    @inbounds for (i, points) in enumerate(cover), point in points
        1 <= point <= npoints || return nothing
        cursor = heads[point]
        if iszero(cursor)
            heads[point] = i
            continue
        end
        if cursor < 0
            j, rest = links[-cursor]
            j == i && continue
            if seen[j] != i
                seen[j] = i
                add_edge!(graph, j, i)
            end
            cursor = rest
        elseif cursor == i
            continue
        end
        while cursor < 0
            j, cursor = links[-cursor]
            if seen[j] != i
                seen[j] = i
                add_edge!(graph, j, i)
            end
        end
        if seen[cursor] != i
            seen[cursor] = i
            add_edge!(graph, cursor, i)
        end
        push!(links, (Int32(i), heads[point]))
        heads[point] = -Int32(length(links))
    end
    return graph
end

TDAmapper.validate(::SimpleNerve) = nothing

@testitem "validate SimpleNerve" begin
    using TDAmapper
    using TDAmapper.Nerves
    @test isnothing(validate(SimpleNerve()))
end

@testitem "SimpleNerve links ignore repeated memberships" begin
    using TDAmapper.Nerves
    import Graphs

    points = EuclideanSpace([[i * 1.0] for i in 1:6])
    for cover in ([[1, 2, 1], [1, 3], [1, 2, 2], Int[], [3, 2, 1], [5, 6]],
                  [[1, 2, 7], [7], [0, 7], [0, 2], [3, 6]])
        graph = Graphs.SimpleGraph(length(cover))
        for i in eachindex(cover), j in 1:(i - 1)
            isdisjoint(cover[i], cover[j]) || Graphs.add_edge!(graph, i, j)
        end
        @test make_graph(points, cover, SimpleNerve()) == graph
    end
end
