"""Spelled-out numbers the app's NumberGuard refuses in model text (principle 9).

One Python copy for the tip checks and the dataset checks. A test keeps it equal to the Swift list in
apple/AgentKit/Sources/AgentKit/NumberGuard.swift.
"""

NUMBER_WORDS = {
    "zero", "one", "two", "three", "four", "five", "six", "seven", "eight", "nine", "ten", "eleven", "twelve", "thirteen",
    "fourteen", "fifteen", "sixteen", "seventeen", "eighteen", "nineteen", "twenty", "thirty", "forty", "fifty", "sixty",
    "seventy", "eighty", "ninety", "hundred", "thousand", "half", "dozen", "percent",
}
