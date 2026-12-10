# -not and ! bind tighter than every comparison operator: -not $a -like 'x'
# parses as (-not $a) -like 'x', so it compares the negated Boolean with 'x'
# instead of testing $a. The comparison belongs in parentheses after -Not.
$script:Ps1NotPrecedenceOperator = @(
	'Ieq', 'Ine', 'Igt', 'Ige', 'Ilt', 'Ile'
	'Ceq', 'Cne', 'Cgt', 'Cge', 'Clt', 'Cle'
	'Ilike', 'Inotlike', 'Clike', 'Cnotlike'
	'Imatch', 'Inotmatch', 'Cmatch', 'Cnotmatch'
	'Icontains', 'Inotcontains', 'Ccontains', 'Cnotcontains'
	'Iin', 'Inotin', 'Cin', 'Cnotin'
	'Ireplace', 'Creplace', 'Isplit', 'Csplit'
	'Is', 'IsNot', 'As'
)

function Get-Ps1NotPrecedenceDiagnostic {
	param([hashtable] $Analysis)
	$Path = $Analysis.Path

	if (-not (Test-Ps1RuleScope $Analysis 'ModuleOrBuild')) { return }

	foreach ($itemBinary in @(Get-Ps1AstNode $Analysis BinaryExpressionAst)) {
		if ("$($itemBinary.Operator)" -notin $script:Ps1NotPrecedenceOperator) { continue }
		if (-not ($itemBinary.Left -is [Management.Automation.Language.UnaryExpressionAst])) { continue }
		if ("$($itemBinary.Left.TokenKind)" -notin @('Not', 'Exclaim')) { continue }

		New-Ps1Diagnostic $Path 'PSAvoidNotBeforeComparison' "-Not binds tighter than $($itemBinary.ErrorPosition.Text), so it negates only the left operand. Use -Not (<left> $($itemBinary.ErrorPosition.Text) <right>) instead." $itemBinary.Extent
	}
}
