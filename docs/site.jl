import DocumenterVitepress

function julia_tda_format(repo, branch, description; publish=false, previews=false)
    decision = publish ? Documenter.deploy_folder(Documenter.auto_detect_deploy_system();
        repo, devbranch=branch, devurl="dev", push_preview=previews) :
        Documenter.DeployDecision(; all_ok=false)
    return DocumenterVitepress.MarkdownVitepress(;
        repo, devbranch=branch, description, deploy_decision=decision)
end

function finish_julia_tda_docs(build)
    for (index, _) in enumerate(eachline(joinpath(build, "bases.txt")))
        site = joinpath(build, string(index))
        source = joinpath(@__DIR__, "src", "assets")
        if isdir(source)
            for (directory, _, paths) in walkdir(source), path in paths
                target = joinpath(site, "assets", relpath(joinpath(directory, path), source))
                mkpath(dirname(target))
                isfile(target) || cp(joinpath(directory, path), target)
            end
        end
        for (directory, subdirectories, paths) in walkdir(site)
            filter!(name -> name ∉ ("assets", "public"), subdirectories)
            for path in paths
                endswith(path, ".html") && path ∉ ("index.html", "404.html") || continue
                target = "../" * path
                redirect = joinpath(directory, first(splitext(path)), "index.html")
                isfile(redirect) && continue
                mkpath(dirname(redirect))
                write(redirect, """
                    <!doctype html>
                    <html lang="en">
                    <meta charset="utf-8">
                    <title>Documentation</title>
                    <link rel="canonical" href="$target">
                    <script>location.replace('$target' + location.search + location.hash)</script>
                    <noscript><meta http-equiv="refresh" content="0; url=$target"></noscript>
                    <p><a href="$target">Continue to the documentation</a></p>
                    </html>
                    """)
            end
        end
    end
end
