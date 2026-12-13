function Show-CloudWatchNamespace
{
    [CmdletBinding()]
    [Alias('cw_ns_show')]
    param (
        [Parameter()]
        [switch]
        $RefreshCache,

        [Parameter(Position = 0)]
        [ValidateSet('Default')]
        [string]
        $View = 'Default',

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

    # For easy pick-up later.
    $_cmdlet_name = $PSCmdlet.MyInvocation.MyCommand.Name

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

    # If there are no namespace to show, exit early.
    if (-not $_cache.Value) { return }

    $_cache.Value["$_acct_id"] | Select-Object -Unique -ExpandProperty Namespace | Sort-Object
}