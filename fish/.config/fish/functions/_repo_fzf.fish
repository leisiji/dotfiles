function _repo_fzf --description 'Internal helper for repo directory/file selection'
    if test (count $argv) -ne 1
        return 1
    end
    set -l type $argv[1]

    # Find .repo root
    set -l root (pwd)
    while test ! -d "$root/.repo" -a "$root" != "/"
        set root (dirname "$root")
    end
    if test "$root" = "/"
        return 1
    end

    # Locate repo_list.sh: $HOME/fzf first, else walk up from this function's
    # real path looking for the dotfiles sibling `zsh/fzf/repo_list.sh`.
    set -l repo_list $HOME/fzf/repo_list.sh
    if not test -f $repo_list
        set -l dir (dirname (realpath (status filename)))
        for i in (seq 1 6)
            set dir (dirname $dir)
            set -l cand $dir/zsh/fzf/repo_list.sh
            if test -f $cand
                set repo_list (realpath $cand)
                break
            end
        end
    end
    if not test -f $repo_list
        echo "_repo_fzf: repo_list.sh not found (expected \$HOME/fzf/repo_list.sh)" >&2
        return 1
    end

    set -l hash (echo -n $root | md5sum | awk '{print $1}')
    set -l cache_file $HOME/.cache/zinit/$hash.$type.zsh
    mkdir -p (dirname $cache_file)
    set -l fzf_opts --height=~50% --layout=reverse --border \
        "--bind=ctrl-r:execute-silent(rm -f $cache_file)+reload($repo_list $type $root | tee $cache_file)"

    if test -f $cache_file
        cat $cache_file | fzf $fzf_opts
    else
        $repo_list $type $root | tee $cache_file | fzf $fzf_opts
    end
end
