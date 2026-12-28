function __fish_autopair --argument-names kind
    set -l open
    set -l close
    switch $kind
        case open_paren
            set open '('
            set close ')'
        case close_paren
            set open ')'
            set close ')'
        case open_brace
            set open '{'
            set close '}'
        case close_brace
            set open '}'
            set close '}'
        case open_bracket
            set open '['
            set close ']'
        case close_bracket
            set open ']'
            set close ']'
        case open_angle
            set open '<'
            set close '>'
        case close_angle
            set open '>'
            set close '>'
        case dquote
            set open '"'
            set close '"'
        case squote
            set open "'"
            set close "'"
        case '*'
            return
    end

    set -l buf (commandline -b)
    set -l pos (commandline -C)
    set -l len (string length -- "$buf")
    set -l next (string sub -s (math $pos + 1) -l 1 -- "$buf")

    switch $kind
        case close_paren close_brace close_bracket close_angle
            # Skip over an existing closing bracket instead of inserting a duplicate.
            if test "$next" = "$close"
                commandline -f forward-char
            else
                commandline -i -- "$open"
            end
        case dquote squote
            if test "$next" = "$close"
                commandline -f forward-char
            else if test $pos -ge $len
                # Only auto-pair a quote when it looks like an opening quote.
                set -l prev ""
                if test $pos -gt 0
                    set prev (string sub -s $pos -l 1 -- "$buf")
                end
                if test -z "$prev"; or string match -qr '^[[:space:]()\[\]{}=:|&;<>$]$' -- "$prev"
                    commandline -i -- "$open$close"
                    commandline -f backward-char
                else
                    commandline -i -- "$open"
                end
            else
                commandline -i -- "$open"
            end
        case '*'
            # Only auto-close at the end of the line; if a character follows, just insert the opener.
            if test $pos -ge $len
                commandline -i -- "$open$close"
                commandline -f backward-char
            else
                commandline -i -- "$open"
            end
    end
end
