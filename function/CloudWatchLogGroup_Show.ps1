using namespace Worker369.AWS

function Show-CloudWatchLogGroup
{
    [CmdletBinding(DefaultParameterSetName = 'All')]
    [Alias('cw_lg_show')]
    param (
        [Parameter(ParameterSetName = 'LogGroupIdentifier')]
        [string]
        $LogGroupIdentifier,

        [Parameter(ParameterSetName = 'LogGroupNamePattern')]
        [string]
        $LogGroupNamePattern,

        [Parameter(ParameterSetName = 'LogGroupNamePrefix')]
        [string]
        $LogGroupNamePrefix,

        [Parameter(Position = 0)]
        [ValidateSet('Encryption', 'General', 'Subscription')]
        [string]
        $View = 'General',

        [ValidateSet($null, 'Encrypted', 'DeletionProtection', 'LogClass', 'Retention')]
        [string]
        $GroupBy = $null,

        [Int[]]
        $Sort,

        [Int[]]
        $Exclude,

        [ScriptBlock]
        $Where = {$true},

        [switch]
        $PassThru,

        [switch]
        $PlainText,

        [switch]
        $NoRowSeparator
    )

    # Use snake_case.
    $_identifier       = $LogGroupIdentifier
    $_pattern          = $LogGroupNamePattern
    $_prefix           = $LogGroupNamePrefix
    $_view             = $View
    $_group_by         = $GroupBy
    $_sort             = $Sort
    $_exclude          = $Exclude
    $_where            = $Where
    $_pass_thru        = $PassThru.IsPresent
    $_plain_text       = $PlainText.IsPresent
    $_no_row_separator = $NoRowSeparator.IsPresent

    $_cmdlet_name = $PSCmdlet.MyInvocation.MyCommand.Name

    $_view_definition = @{
        Encryption = @(
            'LogGroupName', 'KmsKeyId'
        )
        General = @(
            'LogGroupName', 'LogClass', 'DeletionProtection', 'Encrypted',
            'CreationTime', 'StoredBytes', 'Retention'
        )
        Subscription = @(
            'LogGroupName', 'FilterName', 'FilterPattern', 'DestinationArn', 'LastIngestionTime'
        )
    }

    $_select_definition = @{
        CreationTime = {
            $_.CreationTime
        }
        DeletionProtection = {
            New-Checkbox -PlainText:$_plain_text $_.DeletionProtectionEnabled
        }
        DestinationArn = {
            $_subscription_lookup[$_.LogGroupName] | Select-Object -ExpandProperty DestinationArn
        }
        Encrypted = {
            $_encrypted = $_.KmsKeyId -as [bool]
            New-Checkbox -PlainText:$_plain_text $_encrypted
        }
        FilterName = {
            $_subscription_lookup[$_.LogGroupName] | Select-Object -ExpandProperty FilterName
        }
        FilterPattern = {
            $_subscription_lookup[$_.LogGroupName] | Select-Object -ExpandProperty FilterPattern
        }
        KmsKeyId = {
            $_.KmsKeyId
        }
        LogClass = {
            $_.LogGroupClass
        }
        LogGroupName = {
            $_.LogGroupName
        }
        LastIngestionTime = {
            $_last_ingestion_time_lookup[$_.LogGroupName]
        }
        MetricFilters = {
            $_.MetricFilterCount
        }
        Retention = {
            [LogGroupRetention]::FindValue(($_.RetentionInDays ?? -1))
        }
        StoredBytes = {
            New-ByteInfo ($_.StoredBytes ?? 0)
        }
    }

    try {
        Write-Message -Progress $_cmdlet_name 'Fetching Log Groups.'

        switch ($PSCmdlet.ParameterSetName)
        {
            'LogGroupNamePattern' {
                $_log_group_list = Get-CWLLogGroup -Verbose:$false -LogGroupNamePattern $_pattern | ForEach-Object {
                    Get-CWLLogGroup -Verbose:$false -LogGroupIdentifier $_.LogGroupName
                }
            }
            'LogGroupNamePrefix' {
                $_log_group_list = Get-CWLLogGroup -Verbose:$false -LogGroupNamePrefix $_prefix
            }
            'LogGroupIdentifier' {
                $_log_group_list = Get-CWLLogGroup -Verbose:$false -LogGroupIdentifier $_identifier
            }
            default {
                $_log_group_list = Get-CWLLogGroup -Verbose:$false
            }
        }
        # Exit early if there are no log groups to show.
        if (-not $_log_group_list) { return }

        if ($_view -in @('Subscription'))
        {
            Write-Message -Progress $_cmdlet_name 'Fetching Subscription Filters.'
            $_subscription_lookup = @{}
            $_standard_list       = $_log_group_list | Where-Object {$_.LogGroupClass -eq 'STANDARD'}
            foreach ($_log_group in $_standard_list)
            {
                while ($true)
                {
                    try {
                        $_subscription_lookup[$_log_group.LogGroupName] = `
                        Get-CWLSubscriptionFilter -LogGroupName $_log_group.LogGroupName | `
                        Sort-Object FilterName | `
                        Select-Object FilterName, FilterPattern, DestinationArn
                        break
                    }
                    catch {
                        $_is_throttle = `
                            $_.Exception.Message -match 'Throttle|Rate exceeded|TooManyRequests|RequestLimitExceeded'
                        if ($_is_throttle) {
                            Write-Host $_.Exception.Message
                            Start-Sleep -Seconds 1.5
                        } else {
                            Write-Host $_.Exception.Message
                            throw
                        }
                    }
                }
            }
        }

        if ($_view -in @('Subscription'))
        {
            Write-Message -Progress $_cmdlet_name 'Fetching Log Group Last Ingestion Time.'
            $_last_ingestion_time_lookup = @{}
            foreach ($_log_group in $_log_group_list)
            {
                $_last_ingestion_time_lookup[$_log_group.LogGroupName] = `
                    Get-CWLLogStream $_log_group.LogGroupName `
                        -OrderBy LastEventTime `
                        -Descending $true `
                        -NoAutoIteration |
                    Sort-Object -Descending LastIngestionTime | Select-Object -First 1 -ExpandProperty LastIngestionTime
            }
        }
    }
    catch {
        # Remove caught exception emitted into $Error list.
        Pop-ErrorRecord $_

        # Re-throw caught exception.
        $PSCmdlet.ThrowTerminatingError($_)
    }

    # Manufacture the select list, sort list and project list.
    $_select_list, $_sort_list, $_project_list = Get-QueryDefinition `
        -SelectDefinition $_select_definition `
        -ViewDefinition   $_view_definition `
        -View             $_view `
        -GroupBy          $_group_by `
        -Sort             $_sort `
        -Exclude          $_exclude

    # Generate output after sorting and exclusion.
    $_output = $_log_group_list `
        | Select-Object $_select_list `
        | Sort-Object   $_sort_list `
        | Select-Object $_project_list `
        | Where-Object  $_where

    # If -PassThru, put the objects in the pipeline.
    if ($_pass_thru) {$_output; return }

    # If EnableHtmlOutput is set, output html markup.
    if ($global:EnableHtmlOutput) {
        $_output | Format-Html -GroupBy $_group_by | Remove-PSStyle
        return
    }
    # Print out the output to the terminal.
    $_align_left  = @()
    $_align_right = @('Retention')
    $_output | Format-Column `
        -AlignLeft $_align_left `
        -AlignRight $_align_right `
        -GroupBy $_group_by `
        -PlainText:$_plain_text `
        -NoRowSeparator:$_no_row_separator
}