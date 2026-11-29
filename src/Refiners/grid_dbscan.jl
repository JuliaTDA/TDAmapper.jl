# When every point is core and one point suffices for a cluster, DBSCAN
# reduces to connected components of the closed Euclidean radius graph.
@inline function _dbscan_grid_root!(parents, cell)
    cell = Int(cell)
    @inbounds while parents[cell] > 0
        next = Int(parents[cell])
        parents[next] > 0 && (parents[cell] = parents[next])
        cell = next
    end
    return cell
end

@inline function _dbscan_grid_join!(parents, a, b)
    @inbounds begin
        if parents[a] > parents[b]
            a, b = b, a
        end
        parents[a] += parents[b]
        parents[b] = a
    end
    return a
end

function _dbscan_grid_link(positions, points, offsets, first, second, interior, exterior, budget)
    ambiguous = false
    candidates = Int(offsets[second + 1] - offsets[second])
    @inbounds for i in offsets[first]:(offsets[first + 1] - 1)
        budget -= candidates
        budget >= 0 || return false, false, budget
        p = points[positions[i]]
        for j in offsets[second]:(offsets[second + 1] - 1)
            q = points[positions[j]]
            distance = abs2(p[1] - q[1]) + abs2(p[2] - q[2])
            distance < interior && return true, true, budget
            ambiguous |= distance <= exterior
        end
    end
    return !ambiguous, false, budget
end

function _dbscan_grid_components(points, radius)
    n = length(points)
    low = high = first(points)
    @inbounds for p in points
        low = min.(low, p)
        high = max.(high, p)
    end
    scale = max(maximum(abs, low), maximum(abs, high), radius)
    levels = Sys.WORD_SIZE - leading_zeros(n)
    margin = 32 * levels * eps(Float64) * scale
    64 * margin < radius || return nothing

    # A cell of width 0.7r has diameter below r. Cells separated by
    # three or more indices on an axis cannot share an edge. The margin
    # gate leaves room for rounding in both cell coordinates and distances.
    inverse_width = inv(0.7 * radius)
    bounds = (high - low) .* inverse_width
    max_cells = min(4 * Int64(n), Int64(typemax(Int32)) - 1)
    maximum(bounds) < max_cells || return nothing
    nx, ny = floor.(Int, bounds) .+ 1
    ny <= max_cells ÷ nx || return nothing
    ncells = nx * ny
    offsets = zeros(Int32, ncells + 1)
    cells = Vector{Int32}(undef, n)
    @inbounds for i in eachindex(points)
        x, y = points[i]
        cell = 1 + floor(Int, (x - low[1]) * inverse_width) +
               nx * floor(Int, (y - low[2]) * inverse_width)
        cells[i] = cell
        offsets[cell + 1] += 1
    end
    offsets[1] = 1
    @inbounds for cell in 1:ncells
        offsets[cell + 1] += offsets[cell]
    end
    parents = copy(offsets)
    positions = Vector{Int32}(undef, n)
    @inbounds for i in eachindex(cells)
        cell = cells[i]
        positions[parents[cell]] = i
        parents[cell] += 1
    end
    fill!(parents, Int32(-1))
    interior, exterior = abs2(radius - margin), abs2(radius + margin)
    # Bound witness searches between dense neighboring cells with no edge.
    # Charge the row length even when its witness is found early.
    budget = 24 * Int64(n)
    @inbounds for y in 1:ny, x in 1:nx
        cell = nx * (y - 1) + x
        offsets[cell] == offsets[cell + 1] && continue
        root = _dbscan_grid_root!(parents, cell)
        for y2 in y:min(y + 2, ny)
            first_x = y2 == y ? x + 1 : max(1, x - 2)
            for x2 in first_x:min(x + 2, nx)
                other = nx * (y2 - 1) + x2
                offsets[other] == offsets[other + 1] && continue
                target = _dbscan_grid_root!(parents, other)
                root == target && continue
                certified, connected, budget = _dbscan_grid_link(positions, points, offsets,
                                                                  cell, other, interior, exterior, budget)
                # Use the KD-tree when the work budget is spent or rounding
                # at the radius boundary could change the partition.
                certified || return nothing
                connected && (root = _dbscan_grid_join!(parents, root, target))
            end
        end
    end
    @inbounds for cell in 1:ncells
        parents[cell] < 0 && (parents[cell] = 0)
    end
    # As in the tree traversal, rank clusters by their earliest input point.
    labels = Vector{Int}(undef, n)
    group = 0
    @inbounds for i in eachindex(cells)
        root = _dbscan_grid_root!(parents, cells[i])
        if iszero(parents[root])
            group += 1
            parents[root] = -group
        end
        labels[i] = -parents[root]
    end
    return labels
end
