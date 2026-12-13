function Update-CloudWatchMetricCache
{
    [Alias('cw_metric_cache_update')]
    [CmdletBinding()]
    param()

    $_cmdlet_name = $PSCmdlet.MyInvocation.MyCommand.Name

    try {
        if (-not (Get-Variable -Scope Global -ErrorAction SilentlyContinue 'CloudWatchMetricCache')) {
            New-Variable -Scope Global -Name 'CloudWatchMetricCache' -Value @{}
        }

        Write-Message -Progress $_cmdlet_name 'Downloading metrics.'
        $_acct_id = Get-STSCallerIdentity -Verbose:$false | Select-Object -ExpandProperty Account
        $global:CloudWatchMetricCache["$_acct_id"] = Get-CWMetricList -Verbose:$false
    }
    catch {
        # Remove caught exception emitted into $Error list.
        Pop-ErrorRecord $_

        # Re-throw caught exception.
        $PSCmdlet.ThrowTerminatingError($_)
    }
}