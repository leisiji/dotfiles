# fish completion for hunk (https://hunk.dev)
# Generated from `hunk <command> --help` for hunk 0.26.0.

complete -c hunk -f

# ---------------------------------------------------------------------------
# helpers
# ---------------------------------------------------------------------------

function __hunk_git_refs
    command git for-each-ref --format='%(refname:short)' refs/heads refs/remotes refs/tags 2>/dev/null
end

function __hunk_git_commits
    command git log --format='%h' -n 30 2>/dev/null
end

function __hunk_stash_refs
    command git stash list --format='%gd' 2>/dev/null
end

function __hunk_using
    set -l tokens (commandline -opc)
    set -e tokens[1]
    while test (count $tokens) -gt 0; and string match -qr '^-' -- "$tokens[1]"
        set -e tokens[1]
    end
    for part in $argv
        if test (count $tokens) -eq 0
            return 1
        end
        if test "$tokens[1]" != "$part"
            return 1
        end
        set -e tokens[1]
    end
    return 0
end

function __hunk_using_any
    for c in $argv
        if __hunk_using $c
            return 0
        end
    end
    return 1
end

# Like __hunk_using, but the typed tokens must be exactly this command path
# (ignoring leading options). Used for completing a command's subcommands.
function __hunk_using_exact
    set -l tokens (commandline -opc)
    set -e tokens[1]
    set -l positional
    for t in $tokens
        if not string match -qr '^-' -- "$t"
            set -a positional $t
        end
    end
    if test (count $positional) -ne (count $argv)
        return 1
    end
    set -l i 1
    while test $i -le (count $argv)
        if test "$positional[$i]" != "$argv[$i]"
            return 1
        end
        set i (math $i + 1)
    end
    return 0
end

function __hunk_skill_name
    __hunk_using skill show; or __hunk_using skill path
end

function __hunk_ext_exact
    __hunk_using_exact extension; or __hunk_using_exact ext
end

# True when the token before the cursor is an option that expects a value,
# so positional completions (refs, paths) should stay quiet.
function __hunk_pending_option_arg
    set -l tokens (commandline -opc)
    if test (count $tokens) -lt 2
        return 1
    end
    switch $tokens[-1]
        case --mode --cursor-line --theme --agent-context -x --tab-width --file-gap --hunk-gap --wheel-scroll-lines --scroll-off --extension --disable-extension --enable-extension --files --vcs --color --format --repo --file --source --session-path --type --summary --rationale --author --markup --reply-to --old-line --new-line --hunk --comment --start --end --tone --width --method -m --message -F --email -n --max-count --author --grep --since --until --check --path
            return 0
    end
    return 1
end

function __hunk_after_dd
    contains -- -- (commandline -opc)
end

function __hunk_has_opt
    set -l tokens (commandline -opc)
    for o in $argv
        if contains -- $o $tokens
            return 0
        end
    end
    return 1
end

# ---------------------------------------------------------------------------
# global options
# ---------------------------------------------------------------------------

complete -c hunk -s h -l help -d 'Show help'
complete -c hunk -n __fish_use_subcommand -s v -l version -d 'Show version'
complete -c hunk -n __fish_use_subcommand -l experimental -d 'Enable experimental review features (STML)'

# ---------------------------------------------------------------------------
# subcommands
# ---------------------------------------------------------------------------

complete -c hunk -n __fish_use_subcommand -a open -d 'View a file or browse a directory'
complete -c hunk -n __fish_use_subcommand -a diff -d 'Review working tree changes or compare against a target'
complete -c hunk -n __fish_use_subcommand -a show -d 'Review the last commit or a given target'
complete -c hunk -n __fish_use_subcommand -a status -d 'Inspect this workspace and sibling worktrees'
complete -c hunk -n __fish_use_subcommand -a log -d 'Browse repository history'
complete -c hunk -n __fish_use_subcommand -a gh -d 'Review changes hosted on GitHub'
complete -c hunk -n __fish_use_subcommand -a stash -d 'Review a stash entry (git only)'
complete -c hunk -n __fish_use_subcommand -a patch -d 'Review a patch file or stdin'
complete -c hunk -n __fish_use_subcommand -a resume -d 'Reopen a review saved for a terminal restart'
complete -c hunk -n __fish_use_subcommand -a pager -d 'General Git pager wrapper with diff detection'
complete -c hunk -n __fish_use_subcommand -a difftool -d 'Review Git difftool file pairs'
complete -c hunk -n __fish_use_subcommand -a session -d 'Inspect or control a live Hunk session'
complete -c hunk -n __fish_use_subcommand -a markup -d 'Preview experimental STML note markup'
complete -c hunk -n __fish_use_subcommand -a skill -d 'Print a bundled Hunk skill'
complete -c hunk -n __fish_use_subcommand -a extension -d 'Install and manage shared extensions'
complete -c hunk -n __fish_use_subcommand -a update -d 'Update Hunk with the package manager that installed it'
complete -c hunk -n __fish_use_subcommand -a feedback -d 'Send feedback to the Hunk team'
complete -c hunk -n __fish_use_subcommand -a completion -d 'Print a shell completion script'
complete -c hunk -n __fish_use_subcommand -a daemon -d 'Run or control the local Hunk session daemon'

# ---------------------------------------------------------------------------
# common review options (diff, show, patch, pager, difftool, stash show)
# ---------------------------------------------------------------------------

set -l review_cond '__hunk_using_any diff show patch pager difftool; or __hunk_using stash show'

complete -c hunk -n "$review_cond" -l mode -x -a 'auto split unified' -d 'Layout mode'
complete -c hunk -n "$review_cond" -l cursor-line -x -a 'row number off' -d 'Current-line marker style'
complete -c hunk -n "$review_cond" -l theme -x -d 'Named theme override'
complete -c hunk -n "$review_cond" -l agent-context -r -F -d 'JSON sidecar with agent rationale'
complete -c hunk -n "$review_cond" -l pager -d 'Use pager-style chrome'
complete -c hunk -n "$review_cond" -l experimental -d 'Enable experimental features (STML agent-note markup)'
complete -c hunk -n "$review_cond" -l line-numbers -d 'Show line numbers'
complete -c hunk -n "$review_cond" -l no-line-numbers -d 'Hide line numbers'
complete -c hunk -n "$review_cond" -s x -l tab-width -x -d 'Tab stop width: 1-16 (default: 4)'
complete -c hunk -n "$review_cond" -l file-gap -x -d 'File separator rows, including ─: 0-8 (default: 1)'
complete -c hunk -n "$review_cond" -l hunk-gap -x -d 'Blank rows before later hunks: 0-8 (default: 0)'
complete -c hunk -n "$review_cond" -l wheel-scroll-lines -x -a 'auto 1 2 3 4 5 6 7 8 9 10' -d 'Rows per wheel event'
complete -c hunk -n "$review_cond" -l scroll-off -x -d 'Rows kept clear of the viewport edge: 0-40'
complete -c hunk -n "$review_cond" -l wrap -d 'Wrap long diff lines'
complete -c hunk -n "$review_cond" -l no-wrap -d 'Truncate long diff lines to one row'
complete -c hunk -n "$review_cond" -l hunk-headers -d 'Show hunk metadata rows'
complete -c hunk -n "$review_cond" -l no-hunk-headers -d 'Hide hunk metadata rows'
complete -c hunk -n "$review_cond" -l sidebar -d 'Show files pane by default'
complete -c hunk -n "$review_cond" -l no-sidebar -d 'Hide files pane by default'
complete -c hunk -n "$review_cond" -l agent-notes -d 'Show agent notes by default'
complete -c hunk -n "$review_cond" -l no-agent-notes -d 'Hide agent notes by default'
complete -c hunk -n "$review_cond" -l transparent-bg -d 'Let terminal background show through Hunk surfaces'
complete -c hunk -n "$review_cond" -l no-transparent-bg -d 'Paint Hunk surfaces with the active theme'
complete -c hunk -n "$review_cond" -l extension -r -F -d 'Load an extension entry file or directory (repeatable)'
complete -c hunk -n "$review_cond" -l no-extensions -d 'Disable user extensions for this run'
complete -c hunk -n "$review_cond" -l disable-extension -x -d 'Disable one extension for this run (repeatable)'
complete -c hunk -n "$review_cond" -l enable-extension -x -d 'Re-enable one extension for this run (repeatable)'
complete -c hunk -n "$review_cond" -l watch -d 'Auto-reload when the diff input changes'
complete -c hunk -n "$review_cond" -l web -d 'Serve this review in the browser instead of the terminal'
complete -c hunk -n "$review_cond" -l no-open -d 'With --web, print the URL without opening a browser'
complete -c hunk -n "$review_cond" -l no-watch -d 'Do not reload when the input changes (overrides --web and config)'

# ---------------------------------------------------------------------------
# open
# ---------------------------------------------------------------------------

set -l open_cond '__hunk_using open'

complete -c hunk -n "$open_cond" -l theme -x -d 'Named theme override'
complete -c hunk -n "$open_cond" -l line-numbers -d 'Show line numbers'
complete -c hunk -n "$open_cond" -l no-line-numbers -d 'Hide line numbers'
complete -c hunk -n "$open_cond" -l sidebar -d 'Show the directory tree'
complete -c hunk -n "$open_cond" -l no-sidebar -d 'Hide the directory tree'
complete -c hunk -n "$open_cond" -l wrap -d 'Wrap long document lines'
complete -c hunk -n "$open_cond" -l no-wrap -d 'Keep long document lines on one row'
complete -c hunk -n "$open_cond" -s x -l tab-width -x -d 'Tab stop width: 1-16'
complete -c hunk -n "$open_cond; and not __hunk_pending_option_arg" -F

# ---------------------------------------------------------------------------
# diff
# ---------------------------------------------------------------------------

set -l diff_cond '__hunk_using diff'

complete -c hunk -n "$diff_cond" -l staged -d 'Review staged changes'
complete -c hunk -n "$diff_cond" -l cached -d 'Alias for --staged'
complete -c hunk -n "$diff_cond" -l exclude-untracked -d 'Exclude untracked files from working tree reviews'
complete -c hunk -n "$diff_cond" -l files -d 'Compare exactly two concrete files: --files <left> <right>'

# refs / targets for diff (unless after `--` or in --files mode)
complete -c hunk -n "$diff_cond; and not __hunk_after_dd; and not __hunk_has_opt --files -l files; and not __hunk_pending_option_arg" -a '(__hunk_git_refs)' -d 'Git revision'
complete -c hunk -n "$diff_cond; and not __hunk_after_dd; and not __hunk_has_opt --files -l files; and not __hunk_pending_option_arg" -a '..' -d 'Working tree'
# pathspecs after `--` or after --files
complete -c hunk -n "$diff_cond; and __hunk_after_dd" -F
complete -c hunk -n "$diff_cond; and __hunk_has_opt --files -l files; and not __hunk_pending_option_arg" -F

# ---------------------------------------------------------------------------
# show
# ---------------------------------------------------------------------------

set -l show_cond '__hunk_using show'

complete -c hunk -n "$show_cond; and not __hunk_after_dd; and not __hunk_pending_option_arg" -a '(__hunk_git_refs)' -d 'Git revision'
complete -c hunk -n "$show_cond; and __hunk_after_dd" -F

# ---------------------------------------------------------------------------
# status
# ---------------------------------------------------------------------------

set -l status_cond '__hunk_using status'

complete -c hunk -n "$status_cond" -l mode -x -a 'auto split unified' -d 'Layout mode'
complete -c hunk -n "$status_cond" -l cursor-line -x -a 'row number off' -d 'Current-line marker style'
complete -c hunk -n "$status_cond" -l theme -x -d 'Named theme override'
complete -c hunk -n "$status_cond" -l experimental -d 'Enable experimental features (STML agent-note markup)'
complete -c hunk -n "$status_cond" -l line-numbers -d 'Show line numbers'
complete -c hunk -n "$status_cond" -l no-line-numbers -d 'Hide line numbers'
complete -c hunk -n "$status_cond" -s x -l tab-width -x -d 'Tab stop width: 1-16'
complete -c hunk -n "$status_cond" -l file-gap -x -d 'File separator rows: 0-8'
complete -c hunk -n "$status_cond" -l hunk-gap -x -d 'Blank rows before later hunks: 0-8'
complete -c hunk -n "$status_cond" -l wheel-scroll-lines -x -a 'auto 1 2 3 4 5 6 7 8 9 10' -d 'Rows per wheel event'
complete -c hunk -n "$status_cond" -l scroll-off -x -d 'Rows kept clear of the viewport edge: 0-40'
complete -c hunk -n "$status_cond" -l wrap -d 'Wrap long diff lines'
complete -c hunk -n "$status_cond" -l no-wrap -d 'Truncate long diff lines to one row'
complete -c hunk -n "$status_cond" -l hunk-headers -d 'Show hunk metadata rows'
complete -c hunk -n "$status_cond" -l no-hunk-headers -d 'Hide hunk metadata rows'
complete -c hunk -n "$status_cond" -l sidebar -d 'Show files pane by default'
complete -c hunk -n "$status_cond" -l no-sidebar -d 'Hide files pane by default'
complete -c hunk -n "$status_cond" -l agent-notes -d 'Show agent notes by default'
complete -c hunk -n "$status_cond" -l no-agent-notes -d 'Hide agent notes by default'
complete -c hunk -n "$status_cond" -l transparent-bg -d 'Let terminal background show through Hunk surfaces'
complete -c hunk -n "$status_cond" -l no-transparent-bg -d 'Paint Hunk surfaces with the active theme'
complete -c hunk -n "$status_cond" -l extension -r -F -d 'Load an extension entry file or directory (repeatable)'
complete -c hunk -n "$status_cond" -l no-extensions -d 'Disable user extensions for this run'
complete -c hunk -n "$status_cond" -l disable-extension -x -d 'Disable one extension for this run (repeatable)'
complete -c hunk -n "$status_cond" -l enable-extension -x -d 'Re-enable one extension for this run (repeatable)'
complete -c hunk -n "$status_cond" -l vcs -x -a 'git jj' -d 'Select a VCS status provider'
complete -c hunk -n "$status_cond" -l static -d 'Print one snapshot, paging when needed'
complete -c hunk -n "$status_cond" -l json -d 'Emit a version 1 JSON snapshot'
complete -c hunk -n "$status_cond" -l color -x -a 'auto always never' -d 'Color output'

# ---------------------------------------------------------------------------
# log
# ---------------------------------------------------------------------------

set -l log_cond '__hunk_using log'

complete -c hunk -n "$log_cond" -l all -d 'Include history from every provider-visible head'
complete -c hunk -n "$log_cond" -l first-parent -d 'Follow only the first parent of merge commits'
complete -c hunk -n "$log_cond" -s n -l max-count -x -d 'Stop after this many commits'
complete -c hunk -n "$log_cond" -l author -x -d 'Limit commits by author'
complete -c hunk -n "$log_cond" -l grep -x -d 'Limit commits by subject or message'
complete -c hunk -n "$log_cond" -l since -x -d 'Show commits newer than a date'
complete -c hunk -n "$log_cond" -l until -x -d 'Show commits older than a date'
complete -c hunk -n "$log_cond" -l color -x -a 'auto always never' -d 'Color output'
complete -c hunk -n "$log_cond" -l format -x -a 'medium compact' -d 'Static record format'
complete -c hunk -n "$log_cond" -l oneline -d 'Alias for static --format compact'
complete -c hunk -n "$log_cond" -l theme -x -d 'Use the same theme as Hunk review'
complete -c hunk -n "$log_cond" -l ascii -d 'Use an ASCII graph'
complete -c hunk -n "$log_cond" -l static -d 'Print static output, paging when needed'
complete -c hunk -n "$log_cond" -l vcs -x -a 'git jj' -d 'Select a VCS history provider'
complete -c hunk -n "$log_cond" -l extension -r -F -d 'Load an extension entry file or directory (repeatable)'
complete -c hunk -n "$log_cond" -l no-extensions -d 'Disable user extensions for this run'
complete -c hunk -n "$log_cond" -l disable-extension -x -d 'Disable one extension for this run (repeatable)'
complete -c hunk -n "$log_cond" -l enable-extension -x -d 'Re-enable one extension for this run (repeatable)'
complete -c hunk -n "$log_cond; and not __hunk_after_dd; and not __hunk_pending_option_arg" -a '(__hunk_git_refs)' -d 'Git revision'
complete -c hunk -n "$log_cond; and __hunk_after_dd" -F

# ---------------------------------------------------------------------------
# gh
# ---------------------------------------------------------------------------

set -l gh_cond '__hunk_using gh'

complete -c hunk -n '__hunk_using_exact gh' -a pr -d 'Review a GitHub pull request'
complete -c hunk -n '__hunk_using_exact gh' -a commit -d 'Review a GitHub commit'
complete -c hunk -n '__hunk_using_exact gh' -a compare -d 'Review changes between two GitHub refs'

complete -c hunk -n "$gh_cond" -l repo -x -d 'Use an explicit repository: [host/]owner/repo'
complete -c hunk -n "$gh_cond" -l web -d 'Serve the review in the browser'
complete -c hunk -n "$gh_cond" -l no-open -d 'With --web, print the URL without opening a browser'
complete -c hunk -n "$gh_cond" -l no-watch -d 'Do not reload when the input changes'

set -l gh_commit_cond '__hunk_using gh commit'
complete -c hunk -n "$gh_commit_cond; and not __hunk_pending_option_arg" -a '(__hunk_git_commits)' -d 'Commit'

set -l gh_compare_cond '__hunk_using gh compare'
complete -c hunk -n "$gh_compare_cond; and not __hunk_pending_option_arg" -a '(__hunk_git_refs)' -d 'Ref'

# ---------------------------------------------------------------------------
# stash
# ---------------------------------------------------------------------------

set -l stash_cond '__hunk_using stash'

complete -c hunk -n '__hunk_using_exact stash' -a show -d 'Review a stash entry as a full Hunk changeset'
complete -c hunk -n '__hunk_using stash show; and not __hunk_pending_option_arg' -a '(__hunk_stash_refs)' -d 'Stash entry'

# ---------------------------------------------------------------------------
# patch
# ---------------------------------------------------------------------------

set -l patch_cond '__hunk_using patch'

complete -c hunk -n "$patch_cond; and not __hunk_pending_option_arg" -a - -d 'Read patch from stdin'
complete -c hunk -n "$patch_cond; and not __hunk_pending_option_arg" -F

# ---------------------------------------------------------------------------
# difftool
# ---------------------------------------------------------------------------

set -l difftool_cond '__hunk_using difftool'
complete -c hunk -n "$difftool_cond; and not __hunk_pending_option_arg" -F

# ---------------------------------------------------------------------------
# session
# ---------------------------------------------------------------------------

set -l session_cond '__hunk_using session'

complete -c hunk -n '__hunk_using_exact session' -a list -d 'List live Hunk sessions'
complete -c hunk -n '__hunk_using_exact session' -a get -d 'Show one live Hunk session'
complete -c hunk -n '__hunk_using_exact session' -a context -d 'Show the selected file and hunk'
complete -c hunk -n '__hunk_using_exact session' -a review -d 'Export the live review model'
complete -c hunk -n '__hunk_using_exact session' -a navigate -d 'Move a live session to one diff hunk'
complete -c hunk -n '__hunk_using_exact session' -a reload -d 'Replace the contents of one live session'
complete -c hunk -n '__hunk_using_exact session' -a comment -d 'Read or edit live review comments'
complete -c hunk -n '__hunk_using_exact session' -a highlight -d 'Paint or clear attention marks'
complete -c hunk -n '__hunk_using_exact session' -a open -d 'Open a live session review in the browser'

# shared session options
for sub in list get context review navigate reload comment highlight open
    complete -c hunk -n "__hunk_using session $sub" -l repo -r -F -d 'Target the live session whose repo root matches this path'
    complete -c hunk -n "__hunk_using session $sub" -l json -d 'Emit structured JSON'
end

complete -c hunk -n '__hunk_using session review' -l include-patch -d 'Include raw unified diff text for each file'
complete -c hunk -n '__hunk_using session review' -l include-notes -d 'Include live review notes in review output'

set -l nav_cond '__hunk_using session navigate'
complete -c hunk -n "$nav_cond" -l file -r -F -d 'Diff file path as shown by Hunk'
complete -c hunk -n "$nav_cond" -l hunk -x -d '1-based hunk number within the file'
complete -c hunk -n "$nav_cond" -l old-line -x -d '1-based line number on the old side'
complete -c hunk -n "$nav_cond" -l new-line -x -d '1-based line number on the new side'
complete -c hunk -n "$nav_cond" -l comment -x -d 'Jump to the live comment with this id'
complete -c hunk -n "$nav_cond" -l next-comment -d 'Jump to the next annotated hunk'
complete -c hunk -n "$nav_cond" -l prev-comment -d 'Jump to the previous annotated hunk'

set -l reload_cond '__hunk_using session reload'
complete -c hunk -n "$reload_cond" -l session-path -r -F -d 'Target a live session rooted at a different path'
complete -c hunk -n "$reload_cond" -l source -r -F -d 'Load the diff from this directory instead of the session own'
complete -c hunk -n "$reload_cond; and __hunk_after_dd" -a 'diff show' -d 'Review command to replay'

set -l sess_open_cond '__hunk_using session open'
complete -c hunk -n "$sess_open_cond" -l no-open -d 'Print the review URL instead of opening a browser'

# session comment
set -l comment_cond '__hunk_using session comment'
complete -c hunk -n '__hunk_using_exact session comment' -a add -d 'Add one live comment'
complete -c hunk -n '__hunk_using_exact session comment' -a apply -d 'Apply a batch of comments from stdin'
complete -c hunk -n '__hunk_using_exact session comment' -a list -d 'List live comments'
complete -c hunk -n '__hunk_using_exact session comment' -a rm -d 'Remove one live comment'
complete -c hunk -n '__hunk_using_exact session comment' -a clear -d 'Clear live comments'

set -l comment_add_cond '__hunk_using session comment add'
complete -c hunk -n "$comment_add_cond" -l reply-to -x -d 'Reply to this note id'
complete -c hunk -n "$comment_add_cond" -l file -r -F -d 'Diff file path'
complete -c hunk -n "$comment_add_cond" -l old-line -x -d '1-based line number on the old side'
complete -c hunk -n "$comment_add_cond" -l new-line -x -d '1-based line number on the new side'
complete -c hunk -n "$comment_add_cond" -l summary -x -d 'Short comment summary'
complete -c hunk -n "$comment_add_cond" -l rationale -x -d 'Optional rationale text'
complete -c hunk -n "$comment_add_cond" -l author -x -d 'Comment author name'
complete -c hunk -n "$comment_add_cond" -l markup -x -d 'Experimental STML markup'
complete -c hunk -n "$comment_add_cond" -l focus -d 'Focus the new comment'
complete -c hunk -n "$comment_cond; and __hunk_using session comment apply" -l stdin -d 'Read comments from stdin'
complete -c hunk -n "$comment_cond; and __hunk_using session comment apply" -l focus -d 'Focus after applying'

set -l comment_list_cond '__hunk_using session comment list'
complete -c hunk -n "$comment_list_cond" -l file -r -F -d 'Filter by diff file path'
complete -c hunk -n "$comment_list_cond" -l type -x -a 'live all ai agent user' -d 'Comment type filter'

set -l comment_clear_cond '__hunk_using session comment clear'
complete -c hunk -n "$comment_clear_cond" -l file -r -F -d 'Limit to one diff file path'
complete -c hunk -n "$comment_clear_cond" -l include-user -d 'Include user comments'
complete -c hunk -n "$comment_clear_cond" -l all -d 'Clear all comments'
complete -c hunk -n "$comment_clear_cond" -l yes -d 'Skip the confirmation prompt'

# session highlight
set -l highlight_cond '__hunk_using session highlight'
complete -c hunk -n '__hunk_using_exact session highlight' -a add -d 'Paint an attention mark inside a diff line'
complete -c hunk -n '__hunk_using_exact session highlight' -a clear -d 'Clear attention marks'

set -l highlight_add_cond '__hunk_using session highlight add'
complete -c hunk -n "$highlight_add_cond" -l file -r -F -d 'Diff file path'
complete -c hunk -n "$highlight_add_cond" -l old-line -x -d '1-based line number on the old side'
complete -c hunk -n "$highlight_add_cond" -l new-line -x -d '1-based line number on the new side'
complete -c hunk -n "$highlight_add_cond" -l start -x -d '0-based inclusive start offset'
complete -c hunk -n "$highlight_add_cond" -l end -x -d '0-based exclusive end offset'
complete -c hunk -n "$highlight_add_cond" -l tone -x -a 'match current info warning error dim' -d 'Mark tone'
complete -c hunk -n "$highlight_add_cond" -l focus -d 'Add the mark and land the viewport on its line'

complete -c hunk -n '__hunk_using session highlight clear' -l file -r -F -d 'Limit to one diff file path'

# ---------------------------------------------------------------------------
# markup
# ---------------------------------------------------------------------------

set -l markup_cond '__hunk_using markup'
complete -c hunk -n '__hunk_using_exact markup' -a render -d 'Preview STML markup as terminal text'
complete -c hunk -n '__hunk_using_exact markup' -a guide -d 'Print the STML authoring guide'

set -l markup_render_cond '__hunk_using markup render'
complete -c hunk -n "$markup_render_cond" -l width -x -d 'Layout width in columns (default 56)'
complete -c hunk -n "$markup_render_cond" -l color -x -a 'auto always never' -d 'Color output'
complete -c hunk -n "$markup_render_cond" -l theme -x -d 'Hunk theme used to resolve colors'
complete -c hunk -n "$markup_render_cond" -l json -d 'Emit { width, lines, notes } JSON'
complete -c hunk -n "$markup_render_cond; and not __hunk_pending_option_arg" -a - -d 'Read markup from stdin'
complete -c hunk -n "$markup_render_cond; and not __hunk_pending_option_arg" -F

# ---------------------------------------------------------------------------
# skill
# ---------------------------------------------------------------------------

set -l skill_cond '__hunk_using skill'
complete -c hunk -n '__hunk_using_exact skill' -a show -d 'Print the bundled skill'
complete -c hunk -n '__hunk_using_exact skill' -a path -d 'Print the bundled skill path'
complete -c hunk -n '__hunk_skill_name; and not __hunk_pending_option_arg' -a 'hunk-review review hunk-extensions extensions' -d 'Bundled skill name'

# ---------------------------------------------------------------------------
# extension (alias: ext)
# ---------------------------------------------------------------------------

set -l ext_cond '__hunk_using_any extension ext'
complete -c hunk -n '__hunk_ext_exact' -a install -d 'Install a shared extension from Git or npm'
complete -c hunk -n '__hunk_ext_exact' -a list -d 'Show every managed install'
complete -c hunk -n '__hunk_ext_exact' -a update -d 'Refresh one or all managed installs'
complete -c hunk -n '__hunk_ext_exact' -a remove -d 'Delete one managed install'

set -l ext_install_cond '__hunk_using extension install; or __hunk_using ext install'
complete -c hunk -n "$ext_install_cond" -l yes -d 'Skip the confirmation prompt (required without a TTY)'
complete -c hunk -n "$ext_install_cond; and not __hunk_pending_option_arg" -F

# ---------------------------------------------------------------------------
# update
# ---------------------------------------------------------------------------

set -l update_cond '__hunk_using update'
complete -c hunk -n "$update_cond" -l method -x -a 'npm brew curl' -d 'Install method instead of the detected one'
complete -c hunk -n "$update_cond" -l check -d 'Report installed and available versions without installing'

# ---------------------------------------------------------------------------
# feedback
# ---------------------------------------------------------------------------

set -l feedback_cond '__hunk_using feedback'
complete -c hunk -n "$feedback_cond" -s m -l message -x -d 'Message text'
complete -c hunk -n "$feedback_cond" -s F -l file -r -F -d 'Read the message from a file, or stdin with -'
complete -c hunk -n "$feedback_cond" -l email -x -d 'Optional reply address'
complete -c hunk -n "$feedback_cond" -l dry-run -d 'Print exactly what would be sent, then exit'
complete -c hunk -n "$feedback_cond" -l skip-confirm -d 'Send without the confirmation prompt'
complete -c hunk -n "$feedback_cond" -l json -d 'Print the result as JSON'

# ---------------------------------------------------------------------------
# completion
# ---------------------------------------------------------------------------

complete -c hunk -n '__hunk_using_exact completion; and not __hunk_pending_option_arg' -a 'bash zsh' -d 'Shell to complete for'

# ---------------------------------------------------------------------------
# daemon
# ---------------------------------------------------------------------------

set -l daemon_cond '__hunk_using daemon'
complete -c hunk -n '__hunk_using_exact daemon' -a serve -d 'Run the local Hunk session daemon'
complete -c hunk -n '__hunk_using_exact daemon' -a status -d 'Report the daemon build, uptime, and attached windows'
complete -c hunk -n '__hunk_using_exact daemon' -a restart -d 'Replace the daemon with one from this build'

complete -c hunk -n '__hunk_using daemon status' -l json -d 'Emit structured JSON'
complete -c hunk -n '__hunk_using daemon restart' -l yes -d 'Skip the confirmation prompt'
