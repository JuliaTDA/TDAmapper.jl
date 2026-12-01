"""
    Nerves

A module containing nerve implementations for constructing graphs from coverings.

The nerve of a covering is a simplicial complex that captures the intersection 
structure of the covering elements. In the context of mapper algorithms, we 
typically use the 1-skeleton (graph) of this nerve.

# Exports
- [`AbstractNerve`](@ref): Abstract base type for nerve implementations
- [`GraphNerve`](@ref): Abstract type for nerves that produce graphs
- [`SimpleNerve`](@ref): Basic nerve implementation
- [`make_graph`](@ref): Function to construct graphs from coverings

# Types
The module defines two abstract types:
- `AbstractNerve`: Base type for all nerve implementations
- `GraphNerve`: Specialized for nerves that produce graph structures

# Interface
All concrete nerve types must implement:
- `make_graph(X::MetricSpace, cover::Covering, N::AbstractNerve) -> Graph`
"""
module Nerves

using MetricSpaces
using Graphs: SimpleGraph, add_edge!
using TestItems
import ..TDAmapper
using ..TDAmapper: Covering, MapperArgumentError

"""
    AbstractNerve

Abstract base type for all nerve implementations.

Nerve implementations define how to construct a simplicial complex (or its skeleton) 
from a covering of a metric space. Concrete subtypes must implement the `make_graph` 
method.
"""
abstract type AbstractNerve end

"""
    GraphNerve

Abstract type for nerve implementations that produce graph structures.

This is a specialized type of `AbstractNerve` for implementations that construct 
the 1-skeleton (graph) of the nerve complex.
"""
abstract type GraphNerve end

"""
    make_graph(X::MetricSpace, cover::Covering, N::AbstractNerve) -> Graph

Construct a graph from a covering using the specified nerve algorithm.

# Arguments
- `X::MetricSpace`: The metric space containing the data points
- `cover::Covering`: A covering of the metric space
- `N::AbstractNerve`: The nerve algorithm to use

# Returns
- `Graph`: The resulting nerve graph

# Description
This is the main interface function that all nerve implementations must provide. 
The specific algorithm used depends on the concrete type of `N`.

# Note
This is an interface method. Concrete implementations must override this method 
for their specific nerve type.
"""
function make_graph(X::MetricSpace, cover::Covering, N::AbstractNerve)
    error("make_graph not implemented for $(typeof(N)). " *
          "Please implement: make_graph(::MetricSpace, ::Covering, ::$(typeof(N))) -> Graph")
end

# Index each point once per set.
function _point_memberships(cover::Covering)
    memberships = Dict{Int,Vector{Int}}()
    for (i, points) in enumerate(cover), point in points
        sets = get!(Vector{Int}, memberships, point)
        if isempty(sets) || last(sets) != i
            push!(sets, i)
        end
    end

    return memberships
end

@inline function _finish_overlaps!(accept, graph, cover, i, size, counts, touched)
    for j in touched
        accept(counts[j], size, length(cover[j])) && add_edge!(graph, i, j)
        counts[j] = 0
    end
    empty!(touched)
    return nothing
end

function _overlap_graph(accept, cover::Covering)
    memberships = _point_memberships(cover)
    graph = SimpleGraph(length(cover))
    counts = zeros(Int, length(cover))
    touched = Int[]
    seen = Set{Int}()
    for (i, points) in enumerate(cover)
        empty!(seen)
        for point in points
            point in seen && continue
            push!(seen, point)
            sets = memberships[point]
            for k in (searchsortedlast(sets, i) + 1):length(sets)
                j = sets[k]
                iszero(counts[j]) && push!(touched, j)
                counts[j] += 1
            end
        end
        _finish_overlaps!(accept, graph, cover, i, length(points), counts, touched)
    end
    return graph
end

# A first membership lives in the point's head. Later memberships prepend
# a link, whose negative index distinguishes it from a cover element ID.
@inline function _link_nerve_membership!(heads, links, point, i)
    @inbounds cursor = heads[point]
    if cursor == i || (cursor < 0 && @inbounds(links[-cursor][1]) == i)
        return Int32(0)
    end
    if iszero(cursor)
        @inbounds heads[point] = i
    else
        push!(links, (Int32(i), cursor))
        @inbounds heads[point] = -Int32(length(links))
    end
    return cursor
end

@inline function _count_nerve_overlap!(counts, touched, j)
    @inbounds begin
        iszero(counts[j]) && push!(touched, j)
        counts[j] += 1
    end
    return nothing
end

function _one_pass_overlap_graph(accept, cover, npoints, total)
    graph = SimpleGraph(length(cover))
    heads = zeros(Int32, npoints)
    links = NTuple{2,Int32}[]
    sizehint!(links, total - npoints)
    counts = zeros(Int, length(cover))
    touched = Int32[]
    @inbounds for (i, points) in enumerate(cover)
        for point in points
            1 <= point <= npoints || return nothing
            cursor = _link_nerve_membership!(heads, links, point, i)
            iszero(cursor) && continue
            while cursor < 0
                j, cursor = links[-cursor]
                _count_nerve_overlap!(counts, touched, j)
            end
            _count_nerve_overlap!(counts, touched, cursor)
        end
        for j in touched
            accept(counts[j], length(cover[j]), length(points)) && add_edge!(graph, j, i)
            counts[j] = 0
        end
        empty!(touched)
    end
    return graph
end

const _NERVE_POINT_BLOCK = 32_768

function _try_blocked_overlap_graph(accept, cover, npoints)
    nsets = length(cover)
    # The upper triangle costs at most as much as a full vector of heads.
    npoints >= 262_144 && nsets <= 1_024 && nsets * (nsets - 1) ÷ 2 <= npoints ||
        return nothing
    return _blocked_overlap_graph(accept, cover, npoints, _NERVE_POINT_BLOCK)
end

function _blocked_overlap_graph(accept, cover, npoints, block_size)
    for points in cover
        isempty(points) && continue
        1 <= first(points) <= last(points) <= npoints && issorted(points) || return nothing
    end

    nsets = length(cover)
    offsets = [i * (i - 1) ÷ 2 for i in 0:(nsets - 1)]
    counts = zeros(Int32, nsets * (nsets - 1) ÷ 2)
    positions = ones(Int, nsets)
    heads = zeros(Int32, min(block_size, npoints))
    links = NTuple{2,Int32}[]
    @inbounds for start in 1:block_size:npoints
        stop = start + min(block_size - 1, npoints - start)
        fill!(heads, 0)
        empty!(links)
        for (i, points) in enumerate(cover)
            offset = offsets[i]
            position = positions[i]
            while position <= length(points) && points[position] <= stop
                point = points[position] - start + 1
                cursor = _link_nerve_membership!(heads, links, point, i)
                while cursor < 0
                    j, cursor = links[-cursor]
                    counts[offset + j] += Int32(1)
                end
                iszero(cursor) || (counts[offset + cursor] += Int32(1))
                position += 1
            end
            positions[i] = position
        end
    end

    graph = SimpleGraph(nsets)
    @inbounds for i in eachindex(cover), j in 1:(i - 1)
        count = counts[offsets[i] + j]
        if count > 0 && accept(Int(count), length(cover[j]), length(cover[i]))
            add_edge!(graph, j, i)
        end
    end
    return graph
end

# Store memberships contiguously when point IDs index a dense input.
function _indexed_memberships(cover, npoints)
    stops = zeros(Int32, npoints)
    positions = zeros(Int32, npoints)
    @inbounds for (i, points) in enumerate(cover), point in points
        1 <= point <= npoints || return nothing
        if positions[point] != i
            positions[point] = i
            stops[point] += 1
        end
    end
    next = Int32(1)
    @inbounds for point in 1:npoints
        count = stops[point]
        stops[point] = next
        next += count
    end
    sets = Vector{Int32}(undef, next - 1)
    fill!(positions, 0)
    @inbounds for (i, points) in enumerate(cover), point in points
        if positions[point] != i
            positions[point] = i
            sets[stops[point]] = i
            stops[point] += 1
        end
    end
    positions[1] = 1
    @inbounds for point in 2:npoints
        positions[point] = stops[point - 1]
    end
    return sets, positions, stops
end

function _overlap_graph(accept, cover::Covering, npoints)
    total = sum(length, cover; init=0)
    0 < npoints <= total < typemax(Int32) && length(cover) <= typemax(Int32) ||
        return _overlap_graph(accept, cover)
    # Many memberships per point favor contiguous lists over linked traversal.
    if total - npoints <= npoints
        graph = _try_blocked_overlap_graph(accept, cover, npoints)
        graph === nothing || return graph
        graph = _one_pass_overlap_graph(accept, cover, npoints, total)
        return isnothing(graph) ? _overlap_graph(accept, cover) : graph
    end
    indices = _indexed_memberships(cover, npoints)
    isnothing(indices) && return _overlap_graph(accept, cover)
    sets, positions, stops = indices
    graph = SimpleGraph(length(cover))
    counts = zeros(Int, length(cover))
    touched = Int[]
    @inbounds for (i, points) in enumerate(cover)
        for point in points
            position, stop = positions[point], stops[point]
            # A duplicate point in this cover element already advanced the cursor.
            position < stop && sets[position] == i || continue
            positions[point] += 1
            for k in (position + 1):(stop - 1)
                j = sets[k]
                iszero(counts[j]) && push!(touched, j)
                counts[j] += 1
            end
        end
        _finish_overlaps!(accept, graph, cover, i, length(points), counts, touched)
    end
    return graph
end

include("simple_nerve.jl")
include("min_count_nerve.jl")
include("percentage_nerve.jl")
include("jaccard_nerve.jl")
include("simplicial_complex.jl")
include("simplicial_nerve.jl")

export AbstractNerve,
    GraphNerve,
    SimpleNerve,
    MinCountNerve,
    PercentageNerve,
    JaccardNerve,
    SimplicialComplex,
    SimplicialNerve,
    n_vertices, n_edges, n_triangles, dim,
    make_graph

end # module
