// Seed next-word predictions. The keyboard also learns pairs from what the user types.
enum Bigrams {
    static let table: [String: [String]] = {
        var t: [String: [String]] = [:]
        for line in raw.split(separator: "\n") {
            let parts = line.split(separator: ":", maxSplits: 1)
            guard parts.count == 2 else { continue }
            t[String(parts[0]).trimmingCharacters(in: .whitespaces)] =
                parts[1].split(separator: " ").map(String.init)
        }
        return t
    }()

    private static let raw = """
i: am have will think don't was can love just know
i'm: not going so sure a in at on just
i'll: be see let call do send have get
i've: been got never seen had
i'd: love like be have rather
you: are can have know want guys need should will
you're: welcome right not the a so going
your: own way life day phone favorite name
we: are can have should will need were could
we're: going not in all on
they: are were have will said can don't
they're: not going all so
he: is was said has will
she: is was said has will
it: is was will would
it's: a not the so been just going
that: is was would you I sounds
that's: a so the what not great why
this: is was week morning weekend one time year
the: same best first way other time end world day
a: lot good great few little bit new long
an: hour amazing idea email
to: be the do get go see have make me
and: I the then we you it a
of: the my course it your all
in: the a my your bed town
on: the my it your a time
for: the a you me your my sure
with: me you the my a us
at: the home work least a all
is: it a the not that so going
are: you we they there going not
was: a the so it just going really
have: a to you been fun the no
has: been a to the
had: a to been the
do: you it not anything the
don't: know want think have worry
can: you I we be do
can't: wait believe be do
will: be you do have see
would: be you like have love
could: be you have we
should: be we I have
going: to on home
want: to it you me
need: to a it you some
let: me us you
let's: go do get see
let me: know
know: what how if that
see: you it the what
thank: you
thanks: for so a
how: are about was is much many do
what: is are do the time you
where: are is you
when: you is are I
why: not are is do
good: morning night luck job day
happy: birthday new to holidays anniversary
see you: soon later tomorrow
on my: way
talk: to later soon
call: me you
miss: you
love: you it this
so: much I sorry many good
very: much good
much: better more
right: now
come: on to over back home
get: a the to it some home
go: to home back out
got: it a to the
sounds: good great like
good morning: everyone
looking: forward for
how are: you
are you: ok okay sure coming free going
""".lowercased()
}
