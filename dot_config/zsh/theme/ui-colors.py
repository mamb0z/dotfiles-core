# Derive app UI roles without changing the ANSI palette used by terminal output.
import re
import sys


def blend(front, back, amount):
    return '#' + ''.join(f'{round(int(front[i:i+2], 16) * amount + int(back[i:i+2], 16) * (1-amount)):02x}' for i in (1, 3, 5))


def luminance(color):
    channels = [int(color[i:i+2], 16) / 255 for i in (1, 3, 5)]
    return sum(weight * (c / 12.92 if c <= .04045 else ((c + .055) / 1.055) ** 2.4) for c, weight in zip(channels, (.2126, .7152, .0722)))


def contrast_ratio(a, b):
    low, high = sorted((a, b))
    return (high + .05) / (low + .05)


def readable(color, background, minimum=4.5):
    # Only the candidate changes during the shade search.
    fixed = luminance(background)
    target = '#ffffff' if contrast_ratio(1, fixed) > contrast_ratio(0, fixed) else '#000000'
    for step in range(101):
        candidate = blend(target, color, step / 100)
        if contrast_ratio(luminance(candidate), fixed) >= minimum:
            return candidate
    return target


def tint(accent, background, foreground, amount, minimum):
    # Wash a background toward an accent, backing the tint off until foreground
    # text still clears `minimum`. A palette that is already low-contrast by
    # design (Solarized, the softer Everforests) has little headroom to spend on
    # a diff background, and legibility outranks the strength of the tint.
    fixed = luminance(foreground)
    for step in range(round(amount * 100), -1, -1):
        candidate = blend(accent, background, step / 100)
        if contrast_ratio(fixed, luminance(candidate)) >= minimum:
            return candidate
    return background


def derive(bg, fg, *accents):
    # Gogh palettes remain the ANSI source of truth, but app body text must not
    # inherit a foreground that is unreadable against its own background.
    terminal_fg = readable(fg, bg)
    surface = blend(terminal_fg, bg, .07)
    colors = {name: readable(color, surface) for name, color in zip(('red', 'green', 'yellow', 'blue', 'magenta', 'cyan'), accents)}
    selection = blend(colors['blue'], bg, .25)
    roles = dict(bg=bg, fg=readable(terminal_fg, surface), terminal_fg=terminal_fg, surface=surface,
                 muted=readable(blend(terminal_fg, bg, .55), surface),
                 border=readable(blend(terminal_fg, bg, .3), surface, 3), selection=selection,
                 selection_fg=readable(terminal_fg, selection), **colors)
    for name, color in colors.items():
        roles['on_' + name] = readable(bg, color)
    # Tint the background toward the palette's own red and green so a changed
    # line reads as a highlight in either mode: lighter than a dark background,
    # darker than a light one. Delta's built-in diff colors are fixed near-black
    # values that invert into dark holes on a lighter dark theme. Blend the raw
    # accents, not the `readable` ones, which are lightened to carry text.
    red, green, _, _, magenta, cyan = accents
    # The line wash holds whole lines of code, so it keeps the full 4.5:1 floor.
    # Emphasis marks a few changed words inside an already-washed line, where the
    # background shift carries meaning on its own, so it can sit lower.
    for name, accent in (('minus', red), ('plus', green)):
        roles['diff_' + name + '_dimmed'] = tint(accent, bg, roles['fg'], .08, 4.5)
        roles['diff_' + name] = tint(accent, bg, roles['fg'], .15, 4.5)
        roles['diff_' + name + '_emph'] = tint(accent, bg, roles['fg'], .48, 3.5)
    roles['diff_moved_from'] = blend(magenta, bg, .15)
    roles['diff_moved_to'] = blend(cyan, bg, .15)
    # Gutters and blame bands are secondary: legible, but never competing with
    # the code. 3:1 is the floor for text that is not read word by word.
    roles['diff_gutter'] = readable(blend(fg, bg, .45), bg, 3)
    roles.update({f'blame_{step}': blend(fg, bg, step * .05) for step in range(3)})
    # Prompt text sits directly on the terminal background, unlike panel labels.
    roles['prompt_muted'] = readable(roles['muted'], bg)
    for (name, color), raw in zip(colors.items(), accents):
        roles['prompt_' + name] = readable(color, bg)
        # Soften code colors without changing the ANSI slots used by terminal programs.
        syntax = readable(blend(raw, terminal_fg, .75), bg)
        roles['syntax_' + name] = syntax
        roles['on_syntax_' + name] = readable(bg, syntax)
    roles.update(guide=blend(terminal_fg, bg, .22), cursorline=blend(terminal_fg, bg, .055),
                 surface_high=blend(terminal_fg, bg, .16))
    return roles


if __name__ == '__main__':
    values = sys.argv[1:]
    if len(values) != 8 or not all(re.fullmatch(r'#[0-9a-fA-F]{6}', value) for value in values):
        sys.exit('Expected background, foreground, and six ANSI accent colors')
    for key, value in derive(*values).items():
        print(f'theme_ui_{key}={value}')
