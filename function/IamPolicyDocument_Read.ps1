function Read-IamPolicyDocument
{
    [CmdletBinding()]
    [Alias('iam_policy_read')]
    param (
        [Parameter(ValueFromPipeline, Position = 0)]
        [string]
        $PolicyDocument,

        [ValidateSet('Effect', 'Sid', $null)]
        [string]
        $GroupBy = 'Effect',

        [Int[]]
        $Sort,

        [Int[]]
        $Exclude,

        [scriptblock]
        $Where = {$true},

        [switch]
        $PassThru,

        [switch]
        $PlainText,

        [switch]
        $NoRowSeparator
    )

    BEGIN
    {
        $_group_by         = $GroupBy
        $_sort             = $Sort
        $_exclude          = $Exclude
        $_where            = $Where
        $_pass_thru        = $PassThru.IsPresent
        $_plain_text       = $PlainText.IsPresent
        $_no_row_separator = $NoRowSeparator.IsPresent

        $_not     = $PSStyle.Formatting.Error          # Formatting for NotAction, NotResource
        $_bracket = $PSStyle.Dim
        $_reset   = $PSStyle.Reset
        $_func    = $PSStyle.Formatting.Warning
        $_args    = $PSStyle.Formatting.FeedbackText
        $_dash    = $_plain_text ? '-' : "$($PSStyle.Dim)-$($PSStyle.Reset)"

        $_open_bracket  = "$($_bracket)($($_reset)"
        $_close_bracket = "$($_bracket))$($_reset)"
    }

    PROCESS
    {
        $_policy_doc = $PolicyDocument
        $_policy_obj = ConvertFrom-Json -Depth 9 $_policy_doc

        $_statement_list = foreach ($_statement in $_policy_obj.Statement)
        {
            $_effect       = $_statement.Effect ?? 'Allow'
            $_condition    = $_statement.Condition

            $_action       = $_statement.Action    | Sort-Object
            $_not_action   = $_statement.NotAction | Sort-Object | Foreach-Object {
                "$($_not)$($_)$($_reset)"
            }

            $_resource     = $_statement.Resource    | Where-Object {$null -ne $_} | Sort-Object
            $_not_resource = $_statement.NotResource | Where-Object {$null -ne $_} | Sort-Object | ForEach-Object {
                "$($_not)$($_)$($_reset)"
            }

            $_principal            = $_statement.Principal
            $_not_principal        = $_statement.NotPrincipal
            $_not_principal_marker = $_not_principal ? $_not : ''

            $_principal_tranformed = foreach ($_entry in ($_principal ?? $_not_principal))
            {
                if ($_entry.GetType().Name -eq 'PSCustomObject')
                {
                    foreach($_property in $_entry.psobject.Properties)
                    {
                        "$($_not_principal_marker)$($_property.Name):$($_reset)"
                        foreach($_value in $_property.Value)
                        {
                            "  $($_not_principal_marker)- $($_value)$($_reset)"
                        }
                    }
                }
                else
                {
                    "$($_not_principal_marker)$($_entry)$($_reset))"
                }
            }

            $_condition_transformed = foreach ($_entry in $_condition)
            {
                foreach ($_property in $_entry.psobject.Properties)
                {
                    $_this_func = "$($_func)$($_property.Name)$($_reset)"
                    $_this_args = "$($_args)$($_property.Value.psobject.Properties.Name)$($_reset)"

                    "$($_this_func) $($_open_bracket)$($_this_args)$($_close_bracket)"
                }
                foreach ($_value in $_property.Value.psobject.Properties.Value)
                {
                    "  - $($_value)"
                }
            }
            [PSCustomObject]@{
                Sid       = $_statement.Sid ?? $_dash
                Effect    = $_effect
                Action    = $_action ?? $_not_action ?? $_dash
                Resource  = $_resource ?? $_not_resource ?? $_dash
                Principal = $_principal_tranformed ?? $_dash
                Condition = $_condition_transformed ?? $_dash
            }
        }

        $_select_definition = @{
            Sid       = { $_.Sid       }
            Effect    = { $_.Effect    }
            Action    = { $_.Action    }
            Resource  = { $_.Resource  }
            Principal = { $_.Principal }
            Condition = { $_.Condition }
        }
        $_view_definition = @{
            Default = @('Effect', 'Action', 'Resource', 'Principal', 'Condition')
        }

        # Manufacture the select list, sort list and project list.
        $_select_list, $_sort_list, $_project_list = Get-QueryDefinition `
            -SelectDefinition $_select_definition `
            -ViewDefinition   $_view_definition `
            -View             'Default' `
            -GroupBy          $_group_by `
            -Sort             $_sort `
            -Exclude          $_exclude

        # Generate output after sorting and exclusion.
        $_output = $_statement_list `
            | Select-Object $_select_list `
            | Sort-Object   $_sort_list `
            | Select-Object $_project_list `
            | Where-Object  $_where

        # Print out the output. If -PassThru, put the objects in the pipeline.
        if ($_pass_thru) {
            $_output
        } else {
            if ($global:EnableHtmlOutput) {
                $_output | Format-Html -GroupBy $_group_by | Remove-PSStyle
            } else {
                $_output | Format-Column -GroupBy $_group_by -PlainText:$_plain_text -NoRowSeparator:$_no_row_separator
            }
        }
    }
}