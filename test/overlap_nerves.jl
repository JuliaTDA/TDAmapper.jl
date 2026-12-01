using Graphs: edges, src, dst, ne, nv
using TDAmapper, TDAmapper.Nerves

@testset "Point-membership nerves" begin
    X = EuclideanSpace([[Float64(i)] for i in 1:100])
    dense_points = EuclideanSpace(Float64.(1:6))
    complete = [[1, i + 1] for i in 1:96]
    for (nerve, predicate) in [
        (SimpleNerve(), (a, b, k) -> k > 0),
        (MinCountNerve(1), (a, b, k) -> k >= 1),
        (MinCountNerve(2), (a, b, k) -> k >= 2),
        (JaccardNerve(1 / 3), (a, b, k) -> k / (a + b - k) >= 1 / 3),
        (PercentageNerve(0.5, :or), (a, b, k) -> max(k / a, k / b) >= 0.5),
        (PercentageNerve(0.5, :and), (a, b, k) -> min(k / a, k / b) >= 0.5),
    ]
        if predicate(2, 2, 1)
            graphs = Vector{Int}(undef, 100)
            Threads.@threads for i in eachindex(graphs)
                graphs[i] = ne(make_graph(X, complete, nerve))
            end
            @test graphs == fill(4560, 100)
        end

        cover = [[3, 2, 3, 1], Int[], [3, 2], [5, 6], [6], [1, 2, 3, 4]]
        reference = Set((i, j) for i in eachindex(cover) for j in (i + 1):length(cover)
            if !isempty(cover[i]) && !isempty(cover[j]) &&
            predicate(length(cover[i]), length(cover[j]), length(intersect(cover[i], cover[j]))))
        graph = make_graph(X, cover, nerve)
        @test nv(graph) == length(cover)
        @test Set((src(e), dst(e)) for e in edges(graph)) == reference
        dense_graph = make_graph(dense_points, cover, nerve)
        @test dense_graph == graph
        @test nv(make_graph(X, Vector{Int}[], nerve)) == 0
    end
end

@testset "Blocked nerves accumulate distinct members across point blocks" begin
    cover = [[1, 1, 5, 9], [1, 5, 9, 13], [5, 8, 8, 9], Int[], [8, 13]]
    for accept in ((_, _, _) -> true,
                   (count, _, _) -> count >= 3,
                   (count, a, b) -> count / (a + b - count) >= 0.5)
        reference = Nerves._overlap_graph(accept, cover)
        @test Nerves._blocked_overlap_graph(accept, cover, 13, 4) == reference
        @test Nerves._blocked_overlap_graph(accept, [[1, 9, 5, 13]], 13, 4) === nothing
        @test Nerves._blocked_overlap_graph(accept, [[1, 14]], 13, 4) === nothing
    end
end

@testset "Counted nerves on low-overlap covers" begin
    X = EuclideanSpace(Float64.(1:12))
    for cover in ([[2, 1, 2], [1, 2, 3], [4, 1, 2, 1], Int[], collect(5:12)],
                  [[13, 1, 13], [13, 1, 2], [4, 13, 1, 13], Int[], collect(5:12)])
        for (nerve, accepts) in (
            (MinCountNerve(2), (k, a, b) -> k >= 2),
            (JaccardNerve(0.4), (k, a, b) -> k / (a + b - k) >= 0.4),
            (PercentageNerve(0.6, :or), (k, a, b) -> k / min(a, b) >= 0.6),
            (PercentageNerve(0.6, :and), (k, a, b) -> k / max(a, b) >= 0.6),
        )
            expected = Set((i, j) for i in eachindex(cover) for j in (i + 1):length(cover)
                if !isempty(cover[i]) && !isempty(cover[j]) &&
                accepts(length(intersect(cover[i], cover[j])), length(cover[i]), length(cover[j])))
            graph = make_graph(X, cover, nerve)
            @test Set((src(e), dst(e)) for e in edges(graph)) == expected
        end
    end
end
