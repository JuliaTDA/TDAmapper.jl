# Regenerate the documentation figure with CairoMakie and the local TDAmapper
# checkout available in the active project.
using CairoMakie
include(joinpath(@__DIR__, "src", "examples", "edge_evidence.jl"))

ink = "#211831"
violet = "#624087"
muted = "#5d4f6d"
sparse = "#aa4d21"
dense = "#087568"
paper = "#f6f1fa"
figure = Figure(size=(980, 620), backgroundcolor=paper, figure_padding=(38, 38, 32, 30))
Label(figure[0, 1:2], "Which station supports the edge?";
      halign=:left, color=ink, fontsize=33, font=:bold)
Label(figure[1, 1:2], "Three overlapping windows along a synthetic coastal transect";
      halign=:left, color=muted, fontsize=18)

transect = Axis(figure[2, 1:2]; backgroundcolor=paper, xlabel="Distance along coast (km)",
                xlabelcolor=ink, xticks=0:10, xticklabelcolor=muted,
                xgridvisible=false, ygridvisible=false)
hideydecorations!(transect)
hidespines!(transect)
xlims!(transect, -0.42, 10.42)
ylims!(transect, -0.38, 3.62)
for (j, window) in enumerate(intervals)
    y = 4 - j
    poly!(transect, Rect2f(window.a, y - 0.26, window.b - window.a, 0.52);
          color=["#dfceee", "#d2bbe7", "#bba0d5"][j])
    text!(transect, (window.a + window.b) / 2, y;
          text="Window $j", align=(:center, :center), color=ink, fontsize=17)
end
lines!(transect, [0.0, 10.0], [0.0, 0.0]; color="#c9bcd5", linewidth=2)
scatter!(transect, distance, zeros(length(distance)); markersize=10, color=violet)
for (link, color) in [((1, 2), sparse), ((2, 3), dense)]
    shared = distance[witnesses[link]]
    scatter!(transect, shared, zeros(length(shared)); markersize=15,
             color, strokecolor=paper, strokewidth=2)
end

for (col, (model, title)) in enumerate([(simple, "At least one shared station"),
                                       (strict, "At least two shared stations")])
    axis = Axis(figure[3, col]; title, titlealign=:left, titlecolor=ink,
                titlesize=19, backgroundcolor=paper)
    hidedecorations!(axis)
    hidespines!(axis)
    xlims!(axis, 0.55, 3.45)
    ylims!(axis, -0.5, 0.65)
    for (link, color) in [((1, 2), sparse), ((2, 3), dense)]
        left, right = link
        kept = has_edge(model.g, left, right)
        color = kept ? color : "#a59aae"
        lines!(axis, [left, right], [0.0, 0.0]; color, linewidth=3,
               linestyle=kept ? :solid : :dash)
        count = length(witnesses[link])
        text!(axis, (left + right) / 2, 0.29;
              text=kept ? string(count) : "1 · removed",
              align=(:center, :center), color, fontsize=16)
    end
    scatter!(axis, 1:3, zeros(3); color=violet, markersize=32,
             strokecolor=paper, strokewidth=2)
    for i in 1:3
        text!(axis, i, 0.0; text=string(i), align=(:center, :center),
              color=:white, fontsize=16, font=:bold)
    end
end
rowsize!(figure.layout, 2, Relative(0.47))
save(joinpath(@__DIR__, "src", "assets", "edge-evidence.png"), figure)
