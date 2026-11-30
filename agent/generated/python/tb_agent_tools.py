# GENERATED, DO NOT EDIT. Source: agent/tools.yaml
# tools.yaml sha256 9adc4997d2a0dd7e0a1e62504b2e5817a325d49fc325f2b4d1c4471c5960e763
# Regenerate with `make agent-tools`.

VERSION = 1
SOURCE_SHA256 = '9adc4997d2a0dd7e0a1e62504b2e5817a325d49fc325f2b4d1c4471c5960e763'
SCHEMAS = [
    {
        "name": "stroke_lab",
        "description": "Facts about one stroke over the last month - where it hits the strings, sweet spot rate, ball speed, spin, and whether swing speed fades late. Use for \"how is my forehand\", \"where do I hit the strings\", \"am I hitting the sweet spot\". Never use it for drills.",
        "parameters": {
            "type": "object",
            "properties": {
                "stroke": {
                    "type": "string",
                    "enum": [
                        "all",
                        "forehand",
                        "backhand",
                        "serve",
                        "volley"
                    ],
                    "description": "Which stroke; all for every stroke"
                }
            },
            "required": [
                "stroke"
            ]
        }
    },
    {
        "name": "last_shot",
        "description": "Facts about the single most recent shot - stroke, spin type, ball speed and where it hit the strings. Use for \"my last shot\", \"that hit\", \"latest shot\".",
        "parameters": {
            "type": "object",
            "properties": {},
            "required": []
        }
    },
    {
        "name": "session_summary",
        "description": "A summary of the most recent practice session - shots, time, swing and ball speed, most used stroke. Use for \"how was my session\", \"sum up today\", \"how did practice go\".",
        "parameters": {
            "type": "object",
            "properties": {},
            "required": []
        }
    },
    {
        "name": "compare_periods",
        "description": "Compares a stroke this week or month with the week or month before. Use for \"am I getting better\", \"did I improve\", \"how does this week compare\".",
        "parameters": {
            "type": "object",
            "properties": {
                "stroke": {
                    "type": "string",
                    "enum": [
                        "all",
                        "forehand",
                        "backhand",
                        "serve",
                        "volley"
                    ],
                    "description": "Which stroke; all for every stroke"
                },
                "period": {
                    "type": "string",
                    "enum": [
                        "week",
                        "month"
                    ],
                    "description": "week or month"
                }
            },
            "required": [
                "stroke",
                "period"
            ]
        }
    },
    {
        "name": "diagnose",
        "description": "Finds what to work on for one stroke and returns one vetted piece of advice. Use for \"what should I work on\", \"what am I doing wrong\", \"how do I improve\", \"any tips\", \"why do I miss the middle\". Never use it when the player asks for a drill.",
        "parameters": {
            "type": "object",
            "properties": {
                "stroke": {
                    "type": "string",
                    "enum": [
                        "all",
                        "forehand",
                        "backhand",
                        "serve",
                        "volley"
                    ],
                    "description": "Which stroke; all for every stroke"
                }
            },
            "required": [
                "stroke"
            ]
        }
    },
    {
        "name": "make_drill",
        "description": "Makes a practice drill. Use whenever the player asks for a drill, practice, exercise or plan, even if they also describe a problem. Pick the focus that matches the problem.",
        "parameters": {
            "type": "object",
            "properties": {
                "focus": {
                    "type": "string",
                    "enum": [
                        "sweet_spot",
                        "contact_height",
                        "late_fade",
                        "topspin",
                        "slice",
                        "serve",
                        "consistency"
                    ],
                    "description": "sweet_spot: hit the middle; contact_height: hits near the tip or throat; late_fade: tired late in sessions; topspin; slice; serve; consistency"
                },
                "stroke": {
                    "type": "string",
                    "enum": [
                        "all",
                        "forehand",
                        "backhand",
                        "serve",
                        "volley"
                    ],
                    "description": "Which stroke to practise; all if not said"
                }
            },
            "required": [
                "focus",
                "stroke"
            ]
        }
    }
]
FACTS = {
    "stroke_lab": {
        "shots": "number of shots",
        "sweet_pct": "share of shots on the sweet spot",
        "along_cm": "how far from the sweet spot the average hit is, along the racket",
        "along_dir": "which way along the racket: toward the tip or the throat",
        "across_cm": "how far from the centre line the average hit is",
        "across_dir": "which side of centre",
        "ball_speed": "average ball speed",
        "spin_rpm": "average ball spin",
        "top_spin_type": "the most common spin type",
        "fade_pct": "how much swing speed drops late in a session",
        "fade_after_shot": "the shot number after which swing speed drops"
    },
    "last_shot": {
        "stroke": "the stroke",
        "spin_type": "the spin type",
        "ball_speed": "the ball speed",
        "along_cm": "how far from the sweet spot it hit, along the racket",
        "along_dir": "toward the tip or the throat",
        "across_cm": "how far from the centre line it hit",
        "across_dir": "which side of centre"
    },
    "session_summary": {
        "title": "the session name",
        "shots": "number of shots in the session",
        "minutes": "how long the session lasted",
        "swing_speed": "average racket swing speed",
        "ball_speed": "average ball speed",
        "top_stroke": "the stroke hit most"
    },
    "compare_periods": {
        "period": "this week or this month",
        "direction": "better, worse or about the same, by ball speed",
        "ball_speed": "average ball speed this period",
        "ball_change": "change in ball speed from the period before",
        "spin_rpm": "average spin this period",
        "spin_change": "change in spin from the period before",
        "sweet_pct": "share of shots on the sweet spot this period"
    },
    "diagnose": {
        "advice": "the main issue, from the tip library; say it in your own words and keep every {placeholder} exactly as written",
        "target": "the exact change to aim for; keep every {placeholder} exactly as written",
        "measured": "what the racket measured when the best and worst shots are compared; only say this as 'your data shows', keep every {placeholder}",
        "steps": "the coached steps to try; give them as 'try this', do not add or change steps, keep every {placeholder}",
        "progress": "how this has moved since the last check; keep every {placeholder} exactly as written",
        "shots": "number of shots looked at",
        "sweet_pct": "share of shots on the sweet spot",
        "along_cm": "how far from the sweet spot the average hit is, along the racket",
        "along_dir": "toward the tip or the throat",
        "across_cm": "how far from the centre line the average hit is",
        "across_dir": "which side of centre",
        "spin_rpm": "average ball spin",
        "flat_pct": "share of shots with no spin",
        "fade_pct": "how much swing speed drops late in a session",
        "fade_after_shot": "the shot number after which swing speed drops",
        "ball_change": "how much the average ball speed moved from the period before",
        "spread_pct": "how much ball speed varies from shot to shot",
        "target_change": "how much to change to reach the target",
        "target_goal": "the goal value to reach",
        "gap1_by": "the size of the first gap between best and worst shots",
        "gap2_by": "the size of the second gap between best and worst shots",
        "prev_value": "the value at the last check",
        "now_value": "the value now"
    },
    "make_drill": {
        "drill_title": "the drill's name",
        "reps": "hits per set",
        "sets": "number of sets",
        "rest_s": "rest between sets",
        "target": "the goal of the drill"
    }
}
MODEL = {
    "name": "LFM2.5-1.2B-Instruct (QAD Q4_0)",
    "repo": "LiquidAI/LFM2.5-1.2B-Instruct-GGUF",
    "file": "LFM2.5-1.2B-Instruct-QAD-Q4_0.gguf",
    "url": "https://huggingface.co/LiquidAI/LFM2.5-1.2B-Instruct-GGUF/resolve/main/LFM2.5-1.2B-Instruct-QAD-Q4_0.gguf",
    "bytes": 695755488,
    "sha256": "bb741ebb106d543e9de114b843a3d3d73d51c74b5801e69da2abde821a0cb3e1",
    "license": "LFM Open License v1.0",
    "temperature": 0.1,
    "top_k": 50,
    "repeat_penalty": 1.05,
    "context": 4096
}
