$_cmd_lookup = @{
    Namespace = @(
        'Show-CloudWatchMetric'
    )
}

Register-ArgumentCompleter -ParameterName 'Namespace' -CommandName $_cmd_lookup['Namespace'] -ScriptBlock {

    param(
        $_command_name,
        $_parameter_name,
        $_word_to_complete,
        $_command_ast,
        $_fake_bound_parameters
    )

    if (-not (Get-Variable -Scope Global -ErrorAction SilentlyContinue 'CloudWatchMetricCache')) {
        New-Variable -Scope Global -Name 'CloudWatchMetricCache' -Value @{}
    }

    $_acct_id = Get-STSCallerIdentity -Verbose:$false | Select-Object -ExpandProperty Account

    if (-not $global:CloudWatchMetricCache[$_acct_id])
    {
        # Write-Message -Progress 'Please wait' 'Downloading metrics.'
        $global:CloudWatchMetricCache[$_acct_id] = [Amazon.CloudWatch.Model.Metric[]](Get-CWMetricList -Verbose:$false)
    }

    $global:CloudWatchMetricCache[$_acct_id] | Select-Object -Unique -ExpandProperty Namespace |
    Where-Object { $_ -like "$_word_to_complete*" } | Sort-Object | ForEach-Object {

        [System.Management.Automation.CompletionResult]::new(
            $_,               # completionText
            $_,               # listItemText
            'ParameterValue', # resultType
            $_                # toolTip
        )
    }
}