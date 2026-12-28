#!/usr/bin/env perl
# Vérifie les liens entre les documents Markdown d'un dépôt Git.
# Usage : perl check_links.pl DEPOT     (exemple : perl check_links.pl .)
# Aucune dépendance : seulement Git et les modules livrés avec Perl.
use strict;
use warnings;
use utf8;
use Encode qw(decode);
use FindBin;
use lib "$FindBin::Bin/../lib";
use Markdown;
binmode STDOUT, ':encoding(UTF-8)';
binmode STDERR, ':encoding(UTF-8)';

my ($racine) = map { decode('UTF-8', $_) } @ARGV;
defined $racine or die "Usage : check_links.pl DEPOT\n";

# La liste vient de Git : un fichier ignoré ou une majuscule fausse compte comme absent, même sous Windows.
open my $git, '-|', 'git', '-C', $racine, 'ls-files', '-z', '--cached', '--others', '--exclude-standard' or die "git : $!\n";
my @fichiers = map { decode('UTF-8', $_) } do { local $/ = "\0"; map { s/\0\z//r } <$git> };
close $git or die "::error::Liste des fichiers illisible : est-ce un dépôt Git ?\n";

my %connus;
my $md = Markdown->new($racine, sub { $connus{ $_[0] } });
for my $fichier (@fichiers) {
    next unless -e $md->chemin($fichier);    # supprimé, pas encore committé
    $connus{$fichier} = 1;
    my $dossier = $fichier;
    $connus{$dossier} = 1 while $dossier =~ s{/[^/]+\z}{};
}
my @pages = sort grep { /\.md\z/i } keys %connus;
$md->verifier_liens($_) for @pages;
print scalar(@pages), " documents, $md->{liens} liens internes, $md->{erreurs} erreur(s).\n";
exit($md->{erreurs} ? 1 : 0);
