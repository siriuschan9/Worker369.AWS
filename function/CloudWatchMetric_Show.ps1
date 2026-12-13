function Show-CloudWatchMetric
{
    [CmdletBinding()]
    [Alias('cw_metric_show')]
    param (
        [Parameter()]
        [switch]
        $RefreshCache,

        [Parameter(Mandatory)]
        [string]
        $Namespace,

        [Parameter(Position = 0)]
        [ValidateSet('Default')]
        [string]
        $View = 'Default',

        [string]
        $GroupBy = 'Namespace',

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

    # Use snake_case.
    $_refresh_cache    = $RefreshCache.IsPresent
    $_namespace        = $Namespace
    $_view             = $View
    $_group_by         = $GroupBy
    $_sort             = $Sort
    $_exclude          = $Exclude
    $_where            = $Where
    $_pass_thru        = $PassThru.IsPresent
    $_plain_text       = $PlainText.IsPresent
    $_no_row_separator = $NoRowSeparator.IsPresent

    # For easy pick-up later.
    $_cmdlet_name = $PSCmdlet.MyInvocation.MyCommand.Name
    $_dash        = $_plain_text ? '-' : "$($PSStyle.Dim)-$($PSStyle.Reset)"

    try {
        if (-not (Get-Variable -Scope Global -ErrorAction SilentlyContinue 'CloudWatchMetricCache')) {
            New-Variable -Scope Global -Name 'CloudWatchMetricCache' -Value @{}
        }
        $_acct_id = Get-STSCallerIdentity -Verbose:$false | Select-Object -ExpandProperty Account
        $_cache = [ref]$global:CloudWatchMetricCache

        if ($_refresh_cache -or -not $_cache.Value["$_acct_id"]) {
            Write-Message -Progress $_cmdlet_name 'Downloading metrics.'
            $_cache.Value["$_acct_id"] = (Get-CWMetricList -Verbose:$false) -as [Amazon.CloudWatch.Model.Metric[]]
        }
    }
    catch {
        # Remove caught exception emitted into $Error list.
        Pop-ErrorRecord $_

        # Re-throw caught exception.
        $PSCmdlet.ThrowTerminatingError($_)
    }

    # If there are no metrics to show, exit early.
    # if (-not $_cache.Value) { return }

    $_metric_list = $_cache.Value["$_acct_id"] | Where-Object Namespace -eq $_namespace | Sort-Object MetricName

    # If there are no metrics to show, exit early.
    if (-not $_metric_list) { return }

    [string[]]$_dimension_name_list = $_metric_list |
        Select-Object -ExpandProperty Dimensions |
        Select-Object -Unique -ExpandProperty Name

    $_transformed_list = $_metric_list | ForEach-Object {
        $_object = [PSCustomObject]@{
            Namespace = $_namespace
            MetricName = $_.MetricName
        }
        foreach ($_dimension in $_dimension_name_list)
        {
            $_dimension_value = $_.Dimensions | Where-Object Name -eq $_dimension | Select-Object -ExpandProperty Value
            $_dimension_value = $_dimension_value ?? $_dash
            $_object | Add-Member $_dimension $_dimension_value
        }
        $_object
    }

    # Apply default sort order.
    if ($_group_by -eq 'Namespace' -and
        $_view -eq 'Default' -and
        -not $PSBoundParameters.Keys.Contains('Exclude') -and
        -not $PSBoundParameters.Keys.Contains('Sort')
    ) {
        $_sort = @(1) # => Sort by MetricName
    }

    $_select_definition = @{'Namespace' = {$_.Namespace}; 'MetricName' = {$_.MetricName}}
    $_default_view      = @('MetricName')

    foreach ($_dimension in $_dimension_name_list) {
        $_select_definition[$_dimension] = {$_."$_dimension"}.GetNewClosure()
        $_default_view += $_dimension
    }
    $_view_definition   = @{Default = $_default_view}

    # Manufacture the select list, sort list and project list.
    $_select_list, $_sort_list, $_project_list = Get-QueryDefinition `
        -SelectDefinition $_select_definition `
        -ViewDefinition   $_view_definition `
        -View             $_view `
        -GroupBy          $_group_by `
        -Sort             $_sort `
        -Exclude          $_exclude

    # Generate output.
    $_output = $_transformed_list `
        | Select-Object $_select_list | Sort-Object $_sort_list | Select-Object $_project_list | Where-Object $_where

    # If -PassThru, put the objects in the pipeline.
    if ($_pass_thru) {$_output; return }

    # If EnableHtmlOutput is set, output html markup.
    if ($global:EnableHtmlOutput) {
        $_output | Format-Html -GroupBy $_group_by | Remove-PSStyle
        return
    }

    # Print out the output to the terminal.
    $_align_left  = @()
    $_align_right = @()
    $_output | Format-Column `
        -AlignLeft $_align_left `
        -AlignRight $_align_right `
        -GroupBy $_group_by `
        -PlainText:$_plain_text `
        -NoRowSeparator:$_no_row_separator
}