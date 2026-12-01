"""
    Uniform{T<:Real} <: AbstractIntervalCover

A uniform interval covering that divides the range of a filter vector into equally-spaced intervals
with configurable overlap.

# Type Parameters
- `T<:Real`: The numeric type for the expansion parameter

# Fields
- `length::Int`: The number of intervals to create (must be > 1)
- `expansion::T`: The expansion factor for overlap between intervals (must be ≥ 0)
  - 0.0 means intervals just touch at endpoints
  - 1.0 means each interval is doubled in size, creating significant overlap

# Example
```julia
covering = Uniform(length=10, expansion=0.25)
intervals = covering([1.0, 2.0, 3.0, 4.0, 5.0])
```
"""
@kwdef struct Uniform{T<:Real} <: AbstractIntervalCover
    length::Int = 10
    expansion::T = 0.25
end

"""
    (U::Uniform)(x::Vector{<:Real})

Apply the uniform covering to a filter vector `x`.

This is a callable struct implementation that allows a `Uniform` instance to be used
as a function. It delegates to the `uniform` function with the struct's parameters.

# Arguments
- `x::Vector{<:Real}`: The filter vector to be covered

# Returns
- `Vector{Interval}`: A vector of intervals covering the range of `x`

# Example
```julia
covering = Uniform(length=5, expansion=0.1)
intervals = covering([1.0, 2.0, 3.0, 4.0, 5.0])
```
"""
function (U::Uniform)(x::Vector{<:Real})
    uniform(x, length=U.length, expansion=U.expansion)
end

"""
    uniform(x::Vector{<:Real}; length::Integer = 10, expansion::Real = 0.25)

Create a uniform covering of filter vector `x`.

This function creates a uniform interval covering by:
1. Finding the extrema (min and max) of the input vector `x`
2. Dividing this range into `length` equally-spaced points
3. Creating intervals centered at these points with overlap controlled by `expansion`

# Arguments
- `x::Vector{<:Real}`: The filter vector to be covered

# Keyword Arguments
- `length::Integer = 10`: The number of intervals to create (must be > 1)
- `expansion::Real = 0.25`: The expansion factor for interval overlap (must be ≥ 0)
  - 0.0 creates intervals that just touch at their endpoints
  - Higher values create more overlap between adjacent intervals

# Returns
- `Vector{Interval}`: A vector of `Interval` objects covering the range of `x`

# Throws
- `ArgumentError`: If `length ≤ 1` or `expansion < 0`

# Example
```julia
x = [1.0, 2.0, 3.0, 4.0, 5.0]
intervals = uniform(x, length=3, expansion=0.5)
# Creates 3 overlapping intervals covering the range [1.0, 5.0]
```

# Algorithm Details
The algorithm works as follows:
1. Compute the range: `min_x` to `max_x`
2. Create `length` equally-spaced division points
3. Calculate interval radius as: `(step_size / 2) * (1 + expansion)`
4. Create intervals centered at each division point with the calculated radius
"""
function uniform(
    x::Vector{<:Real}
    ; length::Integer=10, expansion::Real=0.25
)
    return _uniform_intervals(() -> extrema(x), length, expansion)
end

function _uniform_intervals(bounds, length, expansion)
    length > 1 || throw(ArgumentError("`length` must be greater than 1"))
    expansion >= 0 || throw(ArgumentError("`expansion` must be non-negative"))

    division = range(bounds()..., length=length)
    radius = ((division[2] - division[1]) / 2) * (1 + expansion)

    return [Interval(i - radius, i + radius) for i ∈ division]
end

function TDAmapper.validate(c::Uniform)
    c.length > 1 || throw(MapperArgumentError("Uniform — length must be > 1, got $(c.length)"))
    c.expansion >= 0 || throw(MapperArgumentError("Uniform — expansion must be ≥ 0, got $(c.expansion)"))
    return nothing
end

@testitem "validate Uniform" begin
    using TDAmapper
    using TDAmapper.IntervalCovers

    @test_throws MapperArgumentError validate(Uniform(length=1, expansion=0.5))
    @test_throws MapperArgumentError validate(Uniform(length=10, expansion=-0.1))
    @test isnothing(validate(Uniform(length=10, expansion=0.25)))
end

@testitem "uniform" begin
    using TDAmapper
    using TDAmapper.IntervalCovers
    x = [0, 1]
    @test_throws ArgumentError uniform(x, length=1)
    @test_throws ArgumentError uniform(x, length=1, expansion=-1)

    U = Uniform(length=2, expansion=0)
    cover = uniform(x, length=2, expansion=0)
    @test U(x) == cover
    @test cover == [Interval(-0.5, 0.5), Interval(0.5, 1.5)]

    cover = uniform(x, length=2, expansion=1)
    @test cover == [Interval(-1.0, 1.0), Interval(0.0, 2.0)]

    for expansion ∈ 0:0.1:1
        local cover = uniform(x, length=2, expansion=expansion)
        @test abs(cover[1].b - cover[2].a) ≈ expansion
    end

    cover = uniform([1, 10], length=10, expansion=1)
    @test length(cover) == 10
    @test cover[1] == Interval(0.0, 2.0)
end
