#!/usr/bin/env perl
# Vérifie un guide en plusieurs langues : un dossier par langue, les mêmes pages dans chacun.
# Usage : perl check_guide.pl DEPOT DOSSIER_DU_GUIDE     (exemple : perl check_guide.pl . docs/guide)
# Aucune dépendance : seulement les modules livrés avec Perl.
use strict;
use warnings;
use utf8;
use Encode qw(decode);
use FindBin;
use lib "$FindBin::Bin/../lib";
use Markdown;
binmode STDOUT, ':encoding(UTF-8)';

my ($racine, $guide) = map { decode('UTF-8', $_) } @ARGV;
defined $guide or die "Usage : check_guide.pl DEPOT DOSSIER_DU_GUIDE\n";
$guide =~ s{^\./|/+$}{}g;
my $md = Markdown->new($racine);
sub erreur { $md->erreur(@_) }
sub chemin { $md->chemin(@_) }
sub contenu { $md->contenu(@_) }
sub dossier {
    opendir my $d, chemin($_[0]) or return;
    return sort grep { !/^\./ } map { decode('UTF-8', $_) } readdir $d;
}

my %pages;
for my $langue (dossier($guide)) {
    my %p = map { $_ => 1 } grep { /\.md$/ } dossier("$guide/$langue");
    $pages{$langue} = \%p if %p;
}
my @langues = sort keys %pages;
if (@langues < 2) {
    print "::error::Moins de deux langues dans « $guide » : un dossier par langue est attendu.\n";
    exit 1;
}

# 1. Les mêmes pages dans toutes les langues, avec un sommaire.
my %toutes = ('README.md' => 1, map { %{ $pages{$_} } } @langues);
for my $langue (@langues) {
    for my $page (sort keys %toutes) {
        erreur("$guide/$langue/$page", 1, "page absente en « $langue »") unless $pages{$langue}{$page};
    }
}

# 2. Chaque page commence par le sélecteur : un lien vers les autres langues, la langue de la page en gras.
# Le nom d'une langue est celui que les liens emploient le plus souvent.
my %noms;
for my $langue (@langues) {
    for my $page (keys %{ $pages{$langue} }) {
        my $premiere = (contenu("$guide/$langue/$page"))[0] // '';
        while ($premiere =~ m{\[([^\]]+)\]\(\.\./([^/)]+)/[^)]+\)}g) { $noms{$2}{$1}++ }
    }
}
my %nom;
for my $langue (@langues) {
    my $n = $noms{$langue} || {};
    ($nom{$langue}) = sort { $n->{$b} <=> $n->{$a} || $a cmp $b } keys %$n;
    $nom{$langue} //= $langue;
}
for my $langue (@langues) {
    for my $page (sort keys %{ $pages{$langue} }) {
        my $fichier = "$guide/$langue/$page";
        my $premiere = (contenu($fichier))[0] // '';
        for my $autre (@langues) {
            my $attendu = $autre eq $langue ? "**$nom{$autre}**" : "[$nom{$autre}](../$autre/$page)";
            erreur($fichier, 1, "le sélecteur de langue n'a pas $attendu") if index($premiere, $attendu) < 0;
        }
        erreur($fichier, 1, "pas de lien vers le sommaire (README.md)")
            if $page ne 'README.md' && index($premiere, '](README.md)') < 0;
    }
}

# 3. Le README du dépôt mène au guide de chaque langue.
my $accueil = -f chemin('README.md');
if ($accueil) {
    my $lignes = join "\n", map { $_->[1] } $md->texte('README.md');
    for my $langue (@langues) {
        erreur('README.md', 1, "pas de lien vers $guide/$langue/README.md")
            unless $lignes =~ m{\]\((?:\./)?\Q$guide/$langue/README.md\E[)#]};
    }
} else {
    erreur('README.md', 1, 'fichier absent');
}

# 4. Les liens et les ancres du guide et du README mènent quelque part. Les adresses web ne sont pas appelées.
for my $fichier (($accueil ? 'README.md' : ()), map { my $l = $_; map { "$guide/$l/$_" } sort keys %{ $pages{$l} } } @langues) {
    $md->verifier_liens($fichier);
}

my $total = scalar keys %toutes;
print "Guide « $guide » : ", scalar(@langues), " langues (@langues), $total pages, $md->{liens} liens internes, $md->{erreurs} erreur(s).\n";
exit($md->{erreurs} ? 1 : 0);
